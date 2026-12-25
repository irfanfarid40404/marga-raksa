import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/alert_feedback_service.dart';
import '../services/app_settings.dart';
import '../services/driver_analyzer.dart';
import '../services/session_manager.dart';
import '../theme/app_theme.dart';

class DriverMonitoringScreen extends StatefulWidget {
  const DriverMonitoringScreen({
    super.key,
    required this.sessionManager,
    required this.appSettings,
    required this.onSwitchToRoad,
    required this.onViewAlertStates,
  });

  final SessionManager sessionManager;
  final AppSettings appSettings;
  final VoidCallback onSwitchToRoad;
  final VoidCallback onViewAlertStates;

  @override
  State<DriverMonitoringScreen> createState() => _DriverMonitoringScreenState();
}

class _DriverMonitoringScreenState extends State<DriverMonitoringScreen> {
  CameraController? _cameraController;
  bool _cameraReady = false;
  final DriverAnalyzer _driverAnalyzer = DriverAnalyzer();
  DriverAnalysisResult _driverResult = DriverAnalysisResult.initial;
  int? _manualOverrideLevel;
  DateTime _lastAnalyzed = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isAnalyzing = false;
  bool _isLandscape = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;
      final frontCam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        frontCam,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      if (!mounted) {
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
    if (_isAnalyzing || _cameraController == null) return;
    final now = DateTime.now();
    if (now.difference(_lastAnalyzed).inMilliseconds < 180) return;
    _lastAnalyzed = now;
    _isAnalyzing = true;

    try {
      final res = await _driverAnalyzer.analyzeCameraImage(
        image,
        _cameraController!.description,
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

  @override
  void dispose() {
    _cameraController?.dispose();
    _driverAnalyzer.dispose();
    super.dispose();
  }

  int get _activeFatigueIndex {
    if (_manualOverrideLevel != null) return _manualOverrideLevel!;
    switch (_driverResult.fatigueLevel) {
      case DriverFatigueLevel.normal:
        return 0;
      case DriverFatigueLevel.warning:
        return 1;
      case DriverFatigueLevel.high:
        return 2;
    }
  }

  @override
  Widget build(BuildContext context) {
    _isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final eyesOpen = _driverResult.eyesOpen;
    final fatigueLevel = _activeFatigueIndex;

    final cameraViewport = _buildCameraViewport(eyesOpen, fatigueLevel);
    final controlSheet = _buildControlSheet(eyesOpen, fatigueLevel);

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
              width: 300,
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
                bottom: 270,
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

  Widget _buildCameraViewport(bool eyesOpen, int fatigueLevel) {
    final previewSize = _cameraController?.value.previewSize;
    final previewW = _isLandscape
        ? (previewSize?.width ?? 640)
        : (previewSize?.height ?? 390);
    final previewH = _isLandscape
        ? (previewSize?.height ?? 480)
        : (previewSize?.width ?? 430);

    return Container(
      color: AppColors.inverseSurface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_cameraReady && _cameraController != null)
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
              'assets/images/driver_cabin_feed.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          CustomPaint(
            painter: _FaceReticlePainter(
              alert: fatigueLevel > 0,
              faceBox: _driverResult.normalizedFaceBox,
              leftEye: _driverResult.leftEye,
              rightEye: _driverResult.rightEye,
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
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: fatigueLevel == 2
                                      ? AppColors.error
                                      : (fatigueLevel == 1
                                            ? AppColors.warning
                                            : AppColors.primary),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  'Kabin Pengemudi • 30 fps',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.titleMd(
                                    color: AppColors.onSurface,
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
                        onTap: widget.onSwitchToRoad,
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
                        const _DriverTopPill(
                          icon: Icons.visibility_outlined,
                          iconColor: AppColors.primary,
                          label: 'Kabin Pengemudi',
                          backgroundColor: AppColors.inverseSurface,
                          textColor: AppColors.inverseOnSurface,
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        GestureDetector(
                          onTap: widget.onSwitchToRoad,
                          child: const _DriverTopPill(
                            icon: Icons.add_road_rounded,
                            iconColor: AppColors.onSurface,
                            label: 'Jalur Jalan',
                            backgroundColor: AppColors.surface,
                            textColor: AppColors.onSurface,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.gutterXs),
                        _DriverTopPill(
                          label: eyesOpen ? 'Mata: Terbuka' : 'Mata: Tertutup',
                          backgroundColor: eyesOpen
                              ? AppColors.surface
                              : AppColors.errorContainer,
                          textColor: eyesOpen
                              ? AppColors.onSurface
                              : AppColors.onErrorContainer,
                        ),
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

  Widget _buildControlSheet(bool eyesOpen, int fatigueLevel) {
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
          Text(
            fatigueLevel == 2
                ? 'Tanda Kelelahan Terdeteksi'
                : 'Status Kelelahan Pengemudi',
            style: AppTypography.headlineMd(
              color: fatigueLevel == 2 ? AppColors.error : AppColors.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.gutterXs),
          Text(
            eyesOpen
                ? 'Mata terbuka • 14 kedipan/mnt • 0 menguap (15m)'
                : 'Mata tertutup ${_driverResult.closedSeconds.toStringAsFixed(1)}d • Tetap waspada',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMd(
              color: AppColors.onSurfaceVariant,
              tabularNums: true,
            ),
          ),
          const SizedBox(height: AppSpacing.gutterMd),
          Row(
            children: [
              Expanded(
                child: _TelemetryTile(
                  icon: Icons.visibility_outlined,
                  label: 'Status Mata',
                  value: eyesOpen ? 'Terbuka' : 'Tertutup',
                ),
              ),
              const SizedBox(width: AppSpacing.gutterSm),
              Expanded(
                child: _TelemetryTile(
                  icon: Icons.sentiment_satisfied_outlined,
                  label: 'Menguap',
                  value: _driverResult.isYawning ? 'Ya' : 'Tidak Ada',
                ),
              ),
              const SizedBox(width: AppSpacing.gutterSm),
              Expanded(
                child: _TelemetryTile(
                  icon: Icons.verified_user_outlined,
                  label: 'Pemantauan',
                  value: _driverResult.faceDetected ? 'Aktif' : 'Mencari',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gutterMd),
          Text(
            'Tingkat Kelelahan',
            style: AppTypography.labelMd(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.gutterXs),
          Row(
            children: [
              _FatiguePill(
                label: 'Normal',
                selected: fatigueLevel == 0,
                onTap: () => setState(() => _manualOverrideLevel = 0),
              ),
              const SizedBox(width: AppSpacing.gutterSm),
              _FatiguePill(
                label: 'Waspada',
                selected: fatigueLevel == 1,
                onTap: () => setState(() => _manualOverrideLevel = 1),
              ),
              const SizedBox(width: AppSpacing.gutterSm),
              _FatiguePill(
                label: 'Tinggi',
                selected: fatigueLevel == 2,
                onTap: () => setState(() => _manualOverrideLevel = 2),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gutterMd),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: widget.onViewAlertStates,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.inverseSurface,
                foregroundColor: AppColors.inverseOnSurface,
                shape: const StadiumBorder(),
              ),
              child: Text(
                'Lihat Status Peringatan',
                style: AppTypography.labelLg(color: AppColors.inverseOnSurface),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverTopPill extends StatelessWidget {
  const _DriverTopPill({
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

class _TelemetryTile extends StatelessWidget {
  const _TelemetryTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.gutterSm),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(icon, size: 22, color: AppColors.onSurface),
          const SizedBox(height: AppSpacing.gutterXs),
          Text(
            label,
            style: AppTypography.labelMd(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.gutterXs),
          Text(
            value,
            style: AppTypography.titleMd(color: AppColors.onSurface),
          ),
        ],
      ),
    );
  }
}

class _FatiguePill extends StatelessWidget {
  const _FatiguePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: selected ? AppColors.inverseSurface : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.full),
            border: selected
                ? null
                : Border.all(color: AppColors.outlineVariant),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTypography.labelLg(
              color: selected
                  ? AppColors.inverseOnSurface
                  : AppColors.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _FaceReticlePainter extends CustomPainter {
  const _FaceReticlePainter({
    required this.alert,
    this.faceBox,
    this.leftEye,
    this.rightEye,
  });

  final bool alert;
  final Rect? faceBox;
  final Offset? leftEye;
  final Offset? rightEye;

  @override
  void paint(Canvas canvas, Size size) {
    final color = alert ? AppColors.error : AppColors.primary;
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final Rect rect;
    if (faceBox != null) {
      rect = Rect.fromLTRB(
        faceBox!.left * size.width,
        faceBox!.top * size.height,
        faceBox!.right * size.width,
        faceBox!.bottom * size.height,
      );
    } else {
      final sx = size.width / 390.0;
      final sy = size.height / 430.0;
      rect = Rect.fromLTRB(138 * sx, 128 * sy, 252 * sx, 268 * sy);
    }

    const double d = 20.0;
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.top + d)
        ..lineTo(rect.left, rect.top)
        ..lineTo(rect.left + d, rect.top),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - d, rect.top)
        ..lineTo(rect.right, rect.top)
        ..lineTo(rect.right, rect.top + d),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.bottom - d)
        ..lineTo(rect.left, rect.bottom)
        ..lineTo(rect.left + d, rect.bottom),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - d, rect.bottom)
        ..lineTo(rect.right, rect.bottom)
        ..lineTo(rect.right, rect.bottom - d),
      stroke,
    );

    final dot = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    if (leftEye != null && rightEye != null) {
      canvas.drawCircle(
        Offset(leftEye!.dx * size.width, leftEye!.dy * size.height),
        3.5,
        dot,
      );
      canvas.drawCircle(
        Offset(rightEye!.dx * size.width, rightEye!.dy * size.height),
        3.5,
        dot,
      );
    } else {
      final sx = size.width / 390.0;
      final sy = size.height / 430.0;
      canvas.drawCircle(Offset(176 * sx, 186 * sy), 2.5, dot);
      canvas.drawCircle(Offset(214 * sx, 186 * sy), 2.5, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _FaceReticlePainter oldDelegate) =>
      oldDelegate.alert != alert ||
      oldDelegate.faceBox != faceBox ||
      oldDelegate.leftEye != leftEye ||
      oldDelegate.rightEye != rightEye;
}
