import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/alert_feedback_service.dart';
import '../services/app_settings.dart';
import '../services/driver_analyzer.dart';
import '../services/lane_analyzer.dart';
import '../services/session_manager.dart';
import '../services/unet_lane_detector.dart';
import '../services/vehicle_detector.dart';
import '../theme/app_theme.dart';

class LiveMonitoringScreen extends StatefulWidget {
  const LiveMonitoringScreen({
    super.key,
    required this.sessionManager,
    required this.appSettings,
    required this.onSwitchToDriver,
    required this.onStop,
    required this.onPreviewWarnings,
  });

  final SessionManager sessionManager;
  final AppSettings appSettings;
  final VoidCallback onSwitchToDriver;
  final VoidCallback onStop;
  final VoidCallback onPreviewWarnings;

  @override
  State<LiveMonitoringScreen> createState() => _LiveMonitoringScreenState();
}

class _LiveMonitoringScreenState extends State<LiveMonitoringScreen> {
  bool _isPaused = false;
  bool _isStopped = false;
  CameraController? _cameraController;
  bool _cameraReady = false;
  final LaneAnalyzer _laneAnalyzer = LaneAnalyzer();
  final UnetLaneDetector _unetLaneDetector = UnetLaneDetector();
  final VehicleDetector _vehicleDetector = VehicleDetector();
  final DriverAnalyzer _driverAnalyzer = DriverAnalyzer();
  CameraController? _frontController;
  bool _frontReady = false;
  DriverAnalysisResult _driverResult = DriverAnalysisResult.initial;
  bool _dualMode = false;
  bool _dualConcurrent = false;
  bool _showingFrontInAlternation = false;
  bool _switchingCamera = false;
  Timer? _alternationTimer;
  static const MethodChannel _cameraInfoChannel = MethodChannel(
    'margaraksa/camera_info',
  );
  DateTime _lastDriverAnalyzed = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isAnalyzingDriver = false;
  LaneAnalysisResult _laneResult = LaneAnalysisResult.initial;
  List<DetectedVehicle> _vehicles = const [];
  DateTime _lastAnalyzed = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isAnalyzing = false;
  bool _isLandscape = false;
  bool _useVideoDataset = false;
  int _videoFrameIndex = 0;
  Uint8List? _currentVideoBytes;
  Timer? _videoTimer;
  static const int _videoFrameCount = 57;

  @override
  void initState() {
    super.initState();
    _unetLaneDetector.init();
    _vehicleDetector.init();
    _initCamera();
  }

  Future<void> _releaseCamera(CameraController? controller) async {
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
  }

  Future<void> _initCamera() async {
    if (_isStopped || kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty || _isStopped || !mounted) return;
      final backCam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        backCam,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      if (_isStopped || !mounted) {
        await controller.dispose();
        return;
      }
      _cameraController = controller;
      setState(() => _cameraReady = true);
      await controller.startImageStream(_onCameraFrame);
    } catch (_) {
      // Fallback to static Stitch feed if camera unavailable/denied
    }
  }

  Future<void> _onCameraFrame(CameraImage image) async {
    if (_isPaused || _isAnalyzing || _cameraController == null) return;
    final now = DateTime.now();
    if (now.difference(_lastAnalyzed).inMilliseconds < 150) return;
    _lastAnalyzed = now;
    _isAnalyzing = true;

    try {
      if (image.planes.isNotEmpty) {
        final hasUv = image.planes.length >= 3;
        final sensorRot = _cameraController!.description.sensorOrientation;
        final uBytes = hasUv ? image.planes[1].bytes : null;
        final vBytes = hasUv ? image.planes[2].bytes : null;
        final uvRow = hasUv ? image.planes[1].bytesPerRow : null;
        final uvStride = hasUv ? (image.planes[1].bytesPerPixel ?? 1) : 1;

        final laneRes = _laneAnalyzer.analyzeYuvFrame(
          yBytes: image.planes[0].bytes,
          width: image.width,
          height: image.height,
          yBytesPerRow: image.planes[0].bytesPerRow,
          sensorOrientation: sensorRot,
          isLandscape: _isLandscape,
          uBytes: uBytes,
          vBytes: vBytes,
          uvBytesPerRow: uvRow,
          uvPixelStride: uvStride,
        );
        if (mounted) {
          setState(() => _laneResult = laneRes);
          if (widget.appSettings.laneDepartureAlert &&
              laneRes.status != LaneStatus.normal) {
            final dir = laneRes.status == LaneStatus.warningLeft
                ? 'Kiri'
                : 'Kanan';
            widget.sessionManager.recordLaneWarning(dir);
            AlertFeedbackService.triggerLaneAlert(widget.appSettings);
          }
        }
      }

      final vehicles = await _vehicleDetector.detectFromCameraImage(
        image,
        _cameraController!.description,
        isLandscape: _isLandscape,
      );

      if (mounted) {
        setState(() => _vehicles = vehicles);
        if (vehicles.any((v) => v.proximity == VehicleProximity.close)) {
          AlertFeedbackService.triggerVehicleAlert(widget.appSettings);
        }
      }
    } catch (_) {
      // Ignore transient frame errors
    } finally {
      _isAnalyzing = false;
    }
  }

  Future<void> _toggleOrientation() async {
    if (_isLandscape) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  void _toggleVideoDataset() {
    setState(() {
      _useVideoDataset = !_useVideoDataset;
      _vehicles = const [];
    });
    if (_useVideoDataset) {
      _startVideoLoop();
    } else {
      _videoTimer?.cancel();
      _videoTimer = null;
    }
  }

  void _startVideoLoop() {
    _videoTimer?.cancel();
    _processNextVideoFrame();
    _videoTimer = Timer.periodic(const Duration(milliseconds: 280), (_) {
      if (!_isPaused && _useVideoDataset) {
        _processNextVideoFrame();
      }
    });
  }

  Future<void> _processNextVideoFrame() async {
    if (_isAnalyzing || !mounted || !_useVideoDataset) return;
    _isAnalyzing = true;
    try {
      final idxStr = _videoFrameIndex.toString().padLeft(3, '0');
      _videoFrameIndex = (_videoFrameIndex + 1) % _videoFrameCount;
      final byteData = await rootBundle.load('assets/jalan_frames/f_$idxStr.jpg');
      final jpgBytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );

      final codec = await ui.instantiateImageCodec(jpgBytes);
      final frameInfo = await codec.getNextFrame();
      final img = frameInfo.image;
      final rgbaData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width;
      final h = img.height;
      img.dispose();

      if (mounted) {
        setState(() => _currentVideoBytes = jpgBytes);
      }

      if (rgbaData != null) {
        final laneRes = _laneAnalyzer.analyzeRgbaFrame(
          rgbaBytes: rgbaData.buffer.asUint8List(),
          width: w,
          height: h,
        );
        if (mounted) {
          setState(() => _laneResult = laneRes);
          if (widget.appSettings.laneDepartureAlert &&
              laneRes.status != LaneStatus.normal) {
            final dir = laneRes.status == LaneStatus.warningLeft
                ? 'Kiri'
                : 'Kanan';
            widget.sessionManager.recordLaneWarning(dir);
            AlertFeedbackService.triggerLaneAlert(widget.appSettings);
          }
        }
      }

      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final tmpFile = File('${Directory.systemTemp.path}/jalan_cur.jpg');
        await tmpFile.writeAsBytes(jpgBytes, flush: true);
        final vehicles = await _vehicleDetector.detectFromFilePath(
          tmpFile.path,
          w,
          h,
        );
        if (mounted) {
          setState(() => _vehicles = vehicles);
        }
      }
    } catch (_) {
      // Ignore frame decode/inference errors
    } finally {
      _isAnalyzing = false;
    }
  }

  Future<bool> _supportsConcurrentCameras() async {
    if (!Platform.isAndroid) return false;
    try {
      final supported = await _cameraInfoChannel.invokeMethod<bool>(
        'supportsConcurrentCameras',
      );
      return supported ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _toggleDualMode() async {
    if (_useVideoDataset) _toggleVideoDataset();
    final enable = !_dualMode;
    setState(() {
      _dualMode = enable;
      _dualConcurrent = false;
      _showingFrontInAlternation = false;
    });

    _alternationTimer?.cancel();
    _alternationTimer = null;

    if (!enable) {
      await _disposeFrontCamera();
      final needBackReinit =
          _cameraController == null ||
          !_cameraController!.value.isInitialized ||
          _cameraController!.description.lensDirection !=
              CameraLensDirection.back;
      if (needBackReinit) {
        await _initSingleCamera(CameraLensDirection.back);
      }
      return;
    }

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    // Step 1: Check native hardware concurrent camera support BEFORE opening 2nd camera
    // (Prevents CameraX on unsupported phones from evicting/breaking the active back camera)
    final canConcurrent = await _supportsConcurrentCameras();
    if (canConcurrent) {
      try {
        final cameras = await availableCameras();
        final backCam = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        );
        final frontCam = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.last,
        );

        if (backCam.name != frontCam.name) {
          final frontCtrl = CameraController(
            frontCam,
            ResolutionPreset.low,
            enableAudio: false,
            imageFormatGroup: Platform.isAndroid
                ? ImageFormatGroup.nv21
                : ImageFormatGroup.bgra8888,
          );
          await frontCtrl.initialize();
          if (!mounted || !_dualMode) {
            await frontCtrl.dispose();
            return;
          }
          _frontController = frontCtrl;
          setState(() {
            _frontReady = true;
            _dualConcurrent = true;
          });
          await frontCtrl.startImageStream(_onFrontCameraFrame);
          return;
        }
      } catch (_) {
        await _disposeFrontCamera();
        if (_cameraController == null ||
            !_cameraController!.value.isInitialized) {
          await _initSingleCamera(CameraLensDirection.back);
        }
      }
    }

    // Step 2: Universal Fallback (works on ALL phones): alternate back & front cameras
    if (mounted && _dualMode) {
      setState(() => _dualConcurrent = false);
      _scheduleNextAlternation(initialQuickSwitch: true);
    }
  }

  void _scheduleNextAlternation({bool initialQuickSwitch = false}) {
    _alternationTimer?.cancel();
    if (_isStopped || _isPaused || !_dualMode || _dualConcurrent || !mounted) {
      return;
    }
    final duration = Duration(
      milliseconds: initialQuickSwitch
          ? 800
          : (_showingFrontInAlternation ? 2500 : 3500),
    );
    _alternationTimer = Timer(duration, () async {
      if (_isStopped ||
          _isPaused ||
          !_dualMode ||
          _dualConcurrent ||
          !mounted) {
        return;
      }
      final nextFront = !_showingFrontInAlternation;
      await _initSingleCamera(
        nextFront ? CameraLensDirection.front : CameraLensDirection.back,
      );
      if (_isStopped || !mounted) return;
      setState(() => _showingFrontInAlternation = nextFront);
      _scheduleNextAlternation();
    });
  }

  Future<void> _initSingleCamera(CameraLensDirection direction) async {
    if (_isStopped ||
        _switchingCamera ||
        kIsWeb ||
        (!Platform.isAndroid && !Platform.isIOS)) {
      return;
    }
    _switchingCamera = true;
    try {
      final old = _cameraController;
      _cameraController = null;
      if (mounted) setState(() => _cameraReady = false);
      if (old != null) {
        await _releaseCamera(old);
        // Give Android CameraX/HAL a brief moment to release the lens before opening the other
        await Future.delayed(const Duration(milliseconds: 120));
      }

      if (_isStopped || !mounted) return;
      final cameras = await availableCameras();
      if (cameras.isEmpty || _isStopped || !mounted) return;
      final cam = cameras.firstWhere(
        (c) => c.lensDirection == direction,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        cam,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      if (_isStopped || !mounted) {
        await controller.dispose();
        return;
      }
      _cameraController = controller;
      setState(() => _cameraReady = true);
      if (_isPaused) {
        try {
          await controller.pausePreview();
        } catch (_) {}
      }
      await controller.startImageStream(
        direction == CameraLensDirection.front
            ? _onFrontCameraFrame
            : _onCameraFrame,
      );
    } catch (_) {
      // Ignore camera switch errors
    } finally {
      _switchingCamera = false;
    }
  }

  Future<void> _disposeFrontCamera() async {
    final old = _frontController;
    _frontController = null;
    if (mounted) setState(() => _frontReady = false);
    await _releaseCamera(old);
  }

  Future<void> _onFrontCameraFrame(CameraImage image) async {
    if (_isPaused || _isAnalyzingDriver) return;
    final ctrl = _dualConcurrent ? _frontController : _cameraController;
    if (ctrl == null) return;

    final now = DateTime.now();
    if (now.difference(_lastDriverAnalyzed).inMilliseconds < 200) return;
    _lastDriverAnalyzed = now;
    _isAnalyzingDriver = true;

    try {
      final res = await _driverAnalyzer.analyzeCameraImage(
        image,
        ctrl.description,
        isLandscape: _isLandscape,
      );
      if (mounted) {
        setState(() => _driverResult = res);
        if (widget.appSettings.fatigueAlert) {
          if (res.fatigueLevel == DriverFatigueLevel.high) {
            widget.sessionManager.recordFatigueWarning('Mata tertutup');
            AlertFeedbackService.triggerFatigueAlert(widget.appSettings);
          } else if (res.isYawning) {
            widget.sessionManager.recordFatigueWarning('Menguap');
            AlertFeedbackService.triggerFatigueAlert(widget.appSettings);
          }
        }
      }
    } catch (_) {
      // Ignore transient frame errors
    } finally {
      _isAnalyzingDriver = false;
    }
  }

  Future<void> _togglePause() async {
    if (_isStopped) return;
    widget.sessionManager.togglePause();
    final paused = widget.sessionManager.isPaused;
    setState(() => _isPaused = paused);

    if (paused) {
      _alternationTimer?.cancel();
      _alternationTimer = null;
      try {
        if (_cameraController?.value.isInitialized ?? false) {
          await _cameraController!.pausePreview();
        }
      } catch (_) {}
      try {
        if (_frontController?.value.isInitialized ?? false) {
          await _frontController!.pausePreview();
        }
      } catch (_) {}
    } else {
      try {
        if (_cameraController?.value.isInitialized ?? false) {
          await _cameraController!.resumePreview();
        }
      } catch (_) {}
      try {
        if (_frontController?.value.isInitialized ?? false) {
          await _frontController!.resumePreview();
        }
      } catch (_) {}
      if (_dualMode && !_dualConcurrent) {
        _scheduleNextAlternation();
      }
    }
  }

  Future<void> _stopMonitoring() async {
    if (_isStopped) return;
    setState(() {
      _isStopped = true;
      _isPaused = false;
      _dualMode = false;
      _dualConcurrent = false;
      _cameraReady = false;
      _frontReady = false;
    });
    _alternationTimer?.cancel();
    _alternationTimer = null;
    _videoTimer?.cancel();
    _videoTimer = null;

    final mainCtrl = _cameraController;
    final frontCtrl = _frontController;
    _cameraController = null;
    _frontController = null;
    await _releaseCamera(mainCtrl);
    await _releaseCamera(frontCtrl);

    if (mounted) {
      widget.onStop();
    }
  }

  @override
  void dispose() {
    _isStopped = true;
    _videoTimer?.cancel();
    _alternationTimer?.cancel();
    final mainCtrl = _cameraController;
    final frontCtrl = _frontController;
    _cameraController = null;
    _frontController = null;
    _releaseCamera(mainCtrl);
    _releaseCamera(frontCtrl);
    _unetLaneDetector.dispose();
    _vehicleDetector.dispose();
    _driverAnalyzer.dispose();
    super.dispose();
  }

  VehicleProximity get _closestVehicleProximity {
    if (_vehicles.isEmpty) return VehicleProximity.none;
    return _vehicles.any((v) => v.proximity == VehicleProximity.close)
        ? VehicleProximity.close
        : VehicleProximity.safe;
  }

  @override
  Widget build(BuildContext context) {
    _isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final isDeparture = _laneResult.status != LaneStatus.normal;
    final departureDir = _laneResult.status == LaneStatus.warningRight
        ? 'Kanan'
        : 'Kiri';
    final vehicleProx = _closestVehicleProximity;

    final cameraViewport = _buildCameraViewport(isDeparture, departureDir, vehicleProx);
    final controlSheet = _buildControlSheet(isDeparture, departureDir);

    if (_isLandscape) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutterSm,
          AppSpacing.gutterSm,
          AppSpacing.gutterSm,
          0,
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: cameraViewport,
              ),
            ),
            const SizedBox(width: AppSpacing.gutterSm),
            SizedBox(
              width: 280,
              child: SingleChildScrollView(child: controlSheet),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                bottom: 170,
                child: cameraViewport,
              ),
              Positioned(
                left: AppSpacing.gutterSm,
                right: AppSpacing.gutterSm,
                bottom: 0,
                child: controlSheet,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCameraViewport(
    bool isDeparture,
    String departureDir,
    VehicleProximity vehicleProx,
  ) {
    final previewSize = _cameraController?.value.previewSize;
    final previewW = _isLandscape
        ? (previewSize?.width ?? 640)
        : (previewSize?.height ?? 390);
    final previewH = _isLandscape
        ? (previewSize?.height ?? 480)
        : (previewSize?.width ?? 500);

    return Container(
      color: AppColors.inverseSurface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_useVideoDataset && _currentVideoBytes != null)
            Image.memory(
              _currentVideoBytes!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            )
          else if (_cameraReady && _cameraController != null)
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: previewW,
                height: previewH,
                child: CameraPreview(_cameraController!),
              ),
            )
          else
            Image.asset(
              'assets/images/road_lane_feed.jpg',
              fit: BoxFit.cover,
            ),
          if (!_showingFrontInAlternation)
            CustomPaint(
              painter: _LaneDetectionOverlayPainter(
                result: _laneResult,
                vehicles: _vehicles,
                sourceSize: _useVideoDataset
                    ? const Size(512, 288)
                    : (_cameraReady && previewSize != null
                          ? Size(previewW, previewH)
                          : null),
              ),
            ),
          // Picture-in-Picture Front Driver Card when Dual-Camera is active
          if (_dualMode)
            Positioned(
              right: AppSpacing.pageMargin,
              bottom: 24,
              child: Container(
                width: 112,
                height: 146,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _driverResult.fatigueLevel != DriverFatigueLevel.normal
                        ? AppColors.error
                        : AppColors.primary,
                    width: 1.8,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_dualConcurrent &&
                        _frontReady &&
                        _frontController != null)
                      CameraPreview(_frontController!)
                    else
                      Container(
                        color: AppColors.surfaceDim,
                        alignment: Alignment.center,
                        child: Icon(
                          _driverResult.eyesOpen
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          size: 30,
                          color: _driverResult.eyesOpen
                              ? AppColors.primary
                              : AppColors.error,
                        ),
                      ),
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _driverResult.isYawning
                              ? 'Menguap'
                              : (_driverResult.eyesOpen
                                    ? 'Mata Terbuka'
                                    : 'Mata Tertutup'),
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.labelSm(
                            color: _driverResult.eyesOpen &&
                                    !_driverResult.isYawning
                                ? AppColors.primary
                                : AppColors.error,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.pageMargin,
                AppSpacing.gutterMd,
                AppSpacing.pageMargin,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.gutterMd,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(
                              AppRadius.full,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: _isPaused
                                            ? AppColors.warning
                                            : AppColors.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.gutterSm),
                                    Flexible(
                                      child: Text(
                                        _isPaused ? 'Dijeda' : 'Pantau Langsung',
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.titleMd(
                                          color: AppColors.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpacing.gutterXs),
                              ListenableBuilder(
                                listenable: widget.sessionManager,
                                builder: (context, _) => Text(
                                  widget.sessionManager.formattedElapsed,
                                  style: AppTypography.labelMd(
                                    color: AppColors.onSurfaceVariant,
                                    tabularNums: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.gutterXs),
                      GestureDetector(
                        onTap: _toggleOrientation,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.screen_rotation_rounded,
                            size: 20,
                            color: AppColors.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.gutterXs),
                      GestureDetector(
                        onTap: widget.onSwitchToDriver,
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.cameraswitch_outlined,
                            size: 20,
                            color: AppColors.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.gutterSm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const _TopPill(
                          icon: Icons.add_road_rounded,
                          iconColor: AppColors.primary,
                          label: 'Jalur Jalan',
                          backgroundColor: AppColors.inverseSurface,
                          textColor: AppColors.inverseOnSurface,
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        GestureDetector(
                          onTap: _toggleDualMode,
                          child: _TopPill(
                            icon: Icons.cameraswitch_rounded,
                            iconColor: _dualMode
                                ? AppColors.primary
                                : AppColors.onSurface,
                            label: _dualMode
                                ? (_dualConcurrent
                                      ? 'Dual: Bersamaan'
                                      : 'Dual: Bergilir')
                                : 'Dual Kamera',
                            backgroundColor: _dualMode
                                ? AppColors.inverseSurface
                                : AppColors.surface,
                            textColor: _dualMode
                                ? AppColors.inverseOnSurface
                                : AppColors.onSurface,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        GestureDetector(
                          onTap: _toggleVideoDataset,
                          child: _TopPill(
                            icon: Icons.play_circle_outline_rounded,
                            iconColor: _useVideoDataset
                                ? AppColors.primary
                                : AppColors.onSurface,
                            label: _useVideoDataset
                                ? 'Video Jalan (Aktif)'
                                : 'Tes Video Jalan',
                            backgroundColor: _useVideoDataset
                                ? AppColors.inverseSurface
                                : AppColors.surface,
                            textColor: _useVideoDataset
                                ? AppColors.inverseOnSurface
                                : AppColors.onSurface,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        GestureDetector(
                          onTap: widget.onSwitchToDriver,
                          child: const _TopPill(
                            icon: Icons.visibility_outlined,
                            iconColor: AppColors.onSurface,
                            label: 'Kabin Pengemudi',
                            backgroundColor: AppColors.surface,
                            textColor: AppColors.onSurface,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        _TopPill(
                          label: isDeparture
                              ? 'Keluar Jalur ($departureDir)'
                              : 'Jalur Lurus',
                          backgroundColor: isDeparture
                              ? AppColors.warningContainer
                              : AppColors.primaryContainer,
                          textColor: isDeparture
                              ? AppColors.onWarningContainer
                              : AppColors.onPrimaryContainer,
                        ),
                        if (vehicleProx != VehicleProximity.none) ...[
                          const SizedBox(width: AppSpacing.gutterXs),
                          _TopPill(
                            icon: Icons.directions_car_rounded,
                            iconColor: vehicleProx == VehicleProximity.close
                                ? AppColors.onErrorContainer
                                : AppColors.onSurface,
                            label: vehicleProx == VehicleProximity.close
                                ? 'Kendaraan Dekat'
                                : 'Kendaraan di Depan',
                            backgroundColor:
                                vehicleProx == VehicleProximity.close
                                ? AppColors.errorContainer
                                : AppColors.surface,
                            textColor: vehicleProx == VehicleProximity.close
                                ? AppColors.onErrorContainer
                                : AppColors.onSurface,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlSheet(bool isDeparture, String departureDir) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutterMd,
        AppSpacing.gutterLg,
        AppSpacing.gutterMd,
        AppSpacing.gutterMd,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.gutterMd,
              vertical: AppSpacing.gutterXs,
            ),
            decoration: BoxDecoration(
              color: _isPaused || isDeparture
                  ? AppColors.warningContainer
                  : AppColors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isPaused
                      ? Icons.pause_circle_rounded
                      : (isDeparture
                            ? Icons.warning_rounded
                            : Icons.check_circle_rounded),
                  size: 18,
                  color: _isPaused || isDeparture
                      ? AppColors.onWarningContainer
                      : AppColors.onPrimaryContainer,
                ),
                const SizedBox(width: AppSpacing.gutterXs),
                Flexible(
                  child: Text(
                    _isPaused
                        ? 'Pemantauan Dijeda'
                        : (isDeparture
                              ? 'Keluar Jalur Terdeteksi'
                              : 'Kondisi Mengemudi Normal'),
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.titleMd(
                      color: _isPaused || isDeparture
                          ? AppColors.onWarningContainer
                          : AppColors.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gutterXs),
          Text(
            isDeparture
                ? 'Bergeser melewati batas marka ${departureDir.toLowerCase()}'
                : 'Pengemudi: Waspada • Kamera belakang & depan aktif',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMd(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.gutterMd),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _togglePause,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      foregroundColor: AppColors.onSurface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.gutterSm,
                      ),
                      side: const BorderSide(color: AppColors.outlineVariant),
                      shape: const StadiumBorder(),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _isPaused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          size: 20,
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _isPaused ? 'Lanjut' : 'Jeda',
                              style: AppTypography.labelLg(
                                color: AppColors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.gutterSm),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _stopMonitoring,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.inverseSurface,
                      foregroundColor: AppColors.inverseOnSurface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.gutterSm,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.stop_rounded,
                          size: 20,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Berhenti',
                              style: AppTypography.labelLg(
                                color: AppColors.inverseOnSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gutterMd),
          GestureDetector(
            onTap: widget.onPreviewWarnings,
            child: Text(
              'Lihat Contoh Peringatan',
              style: AppTypography.labelMd(
                color: AppColors.onSurfaceVariant,
              ).copyWith(decoration: TextDecoration.underline),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopPill extends StatelessWidget {
  const _TopPill({
    this.icon,
    this.iconColor,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final IconData? icon;
  final Color? iconColor;
  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.gutterMd,
        vertical: AppSpacing.gutterXs,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: AppSpacing.gutterXs),
          ],
          Text(label, style: AppTypography.labelMd(color: textColor)),
        ],
      ),
    );
  }
}

class _LaneDetectionOverlayPainter extends CustomPainter {
  const _LaneDetectionOverlayPainter({
    required this.result,
    required this.vehicles,
    this.sourceSize,
  });

  final LaneAnalysisResult result;
  final List<DetectedVehicle> vehicles;
  final Size? sourceSize;

  /// Maps normalized camera image coordinates (0..1) through the exact
  /// `BoxFit.cover` transform used by `CameraPreview`.
  Offset _mapPoint(Offset norm, Size canvasSize) {
    final src = sourceSize;
    if (src == null || src.width <= 0 || src.height <= 0) {
      return Offset(norm.dx * canvasSize.width, norm.dy * canvasSize.height);
    }
    final fitted = applyBoxFit(BoxFit.cover, src, canvasSize);
    final destW = fitted.destination.width;
    final destH = fitted.destination.height;
    final dx = (canvasSize.width - destW) * 0.5;
    final dy = (canvasSize.height - destH) * 0.5;
    return Offset(dx + norm.dx * destW, dy + norm.dy * destH);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final leftPts = result.leftCurve.map((p) => _mapPoint(p, size)).toList();
    final midPts = result.rightCurve.map((p) => _mapPoint(p, size)).toList();
    final outerRightPts = result.outerRightCurve
        .map((p) => _mapPoint(p, size))
        .toList();

    if (leftPts.length < 2 || midPts.length < 2) return;

    final isWarning = result.status != LaneStatus.normal;
    // Warna area Jalur Kiri (hijau seperti finanrl/road-detection1, atau kuning/merah saat keluar jalur)
    final leftLaneFill = isWarning
        ? AppColors.warning.withValues(alpha: 0.28)
        : const Color(0xFF00DC00).withValues(alpha: 0.24);

    final leftPoly = _buildPolygonPath(leftPts, midPts);
    canvas.drawPath(
      leftPoly,
      Paint()
        ..color = leftLaneFill
        ..style = PaintingStyle.fill,
    );

    // Label "JALUR KIRI" di tengah area jalur kiri
    final midIdx = leftPts.length ~/ 2;
    final labelCenter = Offset(
      (leftPts[midIdx].dx + midPts[midIdx].dx) * 0.5,
      (leftPts[midIdx].dy + midPts[midIdx].dy) * 0.5,
    );
    _drawLaneLabel(canvas, 'JALUR KIRI', labelCenter, size);

    // Area Jalur Kanan (merah transparan) jika marka tepi kanan terdeteksi
    if (result.outerRightDetected && outerRightPts.length >= 2) {
      final rightPoly = _buildPolygonPath(midPts, outerRightPts);
      canvas.drawPath(
        rightPoly,
        Paint()
          ..color = const Color(0xFFFF4560).withValues(alpha: 0.22)
          ..style = PaintingStyle.fill,
      );
      final rMidIdx = midPts.length ~/ 2;
      final rightLabelCenter = Offset(
        (midPts[rMidIdx].dx + outerRightPts[rMidIdx].dx) * 0.5,
        (midPts[rMidIdx].dy + outerRightPts[rMidIdx].dy) * 0.5,
      );
      _drawLaneLabel(canvas, 'JALUR KANAN', rightLabelCenter, size);
    }

    // Garis batas kiri (Cyan #00EBFF)
    const leftEdgeColor = Color(0xFF00EBFF);
    // Garis marka tengah (Kuning #FFD600)
    const midEdgeColor = Color(0xFFFFD600);
    // Garis batas kanan (Magenta #FF00FF)
    const rightEdgeColor = Color(0xFFFF00FF);

    _drawCurveWithPoints(
      canvas,
      leftPts,
      isWarning && result.status == LaneStatus.warningLeft
          ? AppColors.error
          : leftEdgeColor,
      3.5,
    );
    _drawCurveWithPoints(
      canvas,
      midPts,
      isWarning && result.status == LaneStatus.warningRight
          ? AppColors.error
          : midEdgeColor,
      3.5,
    );
    if (result.outerRightDetected && outerRightPts.length >= 2) {
      _drawCurveWithPoints(canvas, outerRightPts, rightEdgeColor, 3.0);
    }

    final centerX = size.width * 0.5;
    final dashPaint = Paint()
      ..color = AppColors.surface
      ..strokeWidth = 2.0;

    double y = size.height * 0.85;
    final endY = size.height * 0.92;
    const dash = 4.0;
    while (y < endY) {
      final nextY = (y + dash).clamp(0.0, endY);
      canvas.drawLine(Offset(centerX, y), Offset(centerX, nextY), dashPaint);
      y += dash * 2;
    }

    for (final v in vehicles) {
      final topLeft = _mapPoint(Offset(v.box.left, v.box.top), size);
      final bottomRight = _mapPoint(Offset(v.box.right, v.box.bottom), size);
      final rect = Rect.fromPoints(topLeft, bottomRight);
      final boxColor = v.proximity == VehicleProximity.close
          ? AppColors.error
          : AppColors.primary;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(8)),
        Paint()
          ..color = boxColor
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: ' ${v.label} ${(v.confidence * 100).round()}% ',
          style: TextStyle(
            color: AppColors.inverseOnSurface,
            backgroundColor: boxColor,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(rect.left, (rect.top - 16).clamp(0.0, size.height)),
      );
    }
  }

  Path _buildPolygonPath(List<Offset> leftPts, List<Offset> rightPts) {
    final poly = Path()..moveTo(leftPts.first.dx, leftPts.first.dy);
    for (int i = 1; i < leftPts.length; i++) {
      poly.lineTo(leftPts[i].dx, leftPts[i].dy);
    }
    for (int i = rightPts.length - 1; i >= 0; i--) {
      poly.lineTo(rightPts[i].dx, rightPts[i].dy);
    }
    poly.close();
    return poly;
  }

  void _drawCurveWithPoints(
    Canvas canvas,
    List<Offset> pts,
    Color color,
    double width,
  ) {
    canvas.drawPath(
      _buildSmoothPath(pts),
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;
    for (int i = 1; i < pts.length - 1; i += 2) {
      canvas.drawCircle(pts[i], 2.4, dotPaint);
    }
  }

  void _drawLaneLabel(
    Canvas canvas,
    String text,
    Offset center,
    Size canvasSize,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.90),
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          shadows: const [Shadow(color: Colors.black87, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = (center.dx - tp.width * 0.5).clamp(8.0, canvasSize.width - tp.width - 8.0);
    final y = (center.dy - tp.height * 0.5).clamp(8.0, canvasSize.height - tp.height - 8.0);
    tp.paint(canvas, Offset(x, y));
  }

  Path _buildSmoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final mid = Offset(
        (pts[i].dx + pts[i + 1].dx) * 0.5,
        (pts[i].dy + pts[i + 1].dy) * 0.5,
      );
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  @override
  bool shouldRepaint(covariant _LaneDetectionOverlayPainter oldDelegate) =>
      oldDelegate.result != result ||
      oldDelegate.vehicles != vehicles ||
      oldDelegate.sourceSize != sourceSize;
}
