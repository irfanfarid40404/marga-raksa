import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

enum DriverFatigueLevel { normal, warning, high }

class DriverAnalysisResult {
  const DriverAnalysisResult({
    required this.faceDetected,
    required this.eyesOpen,
    required this.isYawning,
    required this.fatigueLevel,
    required this.closedSeconds,
    this.normalizedFaceBox,
    this.leftEye,
    this.rightEye,
  });

  final bool faceDetected;
  final bool eyesOpen;
  final bool isYawning;
  final DriverFatigueLevel fatigueLevel;
  final double closedSeconds;
  final Rect? normalizedFaceBox;
  final Offset? leftEye;
  final Offset? rightEye;

  static const DriverAnalysisResult initial = DriverAnalysisResult(
    faceDetected: true,
    eyesOpen: true,
    isYawning: false,
    fatigueLevel: DriverFatigueLevel.normal,
    closedSeconds: 0.0,
  );
}

/// Driver fatigue analyzer powered by Google MediaPipe Face Landmarker on Android
/// (`margaraksa/face_landmarker` MethodChannel with 478 landmarks + blendshapes:
/// `eyeBlinkLeft`, `eyeBlinkRight`, `jawOpen`), with ML Kit fallback on iOS.
class DriverAnalyzer {
  DriverAnalyzer({
    this.blinkThreshold = 0.55,
    this.yawnThreshold = 0.45,
    this.drowsySeconds = 1.5,
  }) : _mlkitDetector = Platform.isAndroid
           ? null
           : FaceDetector(
               options: FaceDetectorOptions(
                 enableClassification: true,
                 enableTracking: true,
                 performanceMode: FaceDetectorMode.fast,
               ),
             );

  static const MethodChannel _channel = MethodChannel(
    'margaraksa/face_landmarker',
  );

  final double blinkThreshold;
  final double yawnThreshold;
  final double drowsySeconds;
  final FaceDetector? _mlkitDetector;
  DateTime? _closedSince;

  Future<DriverAnalysisResult> analyzeCameraImage(
    CameraImage image,
    CameraDescription camera, {
    bool isLandscape = false,
  }) async {
    final effectiveRot = isLandscape
        ? (camera.sensorOrientation - 90 + 360) % 360
        : camera.sensorOrientation;

    if (Platform.isAndroid) {
      return _analyzeWithMediaPipe(image, effectiveRot);
    }
    return _analyzeWithMlKit(image, camera, effectiveRot);
  }

  Future<DriverAnalysisResult> _analyzeWithMediaPipe(
    CameraImage image,
    int rotation,
  ) async {
    if (image.planes.isEmpty) return DriverAnalysisResult.initial;

    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final nv21 = allBytes.done().buffer.asUint8List();

    final res = await _channel.invokeMapMethod<String, dynamic>('detect', {
      'nv21': nv21,
      'width': image.width,
      'height': image.height,
      'rotation': rotation,
    });

    if (res == null || res['faceDetected'] != true) {
      _closedSince = null;
      return const DriverAnalysisResult(
        faceDetected: false,
        eyesOpen: true,
        isYawning: false,
        fatigueLevel: DriverFatigueLevel.normal,
        closedSeconds: 0.0,
      );
    }

    final blinkL = (res['eyeBlinkLeft'] as num?)?.toDouble() ?? 0.0;
    final blinkR = (res['eyeBlinkRight'] as num?)?.toDouble() ?? 0.0;
    final jawOpen = (res['jawOpen'] as num?)?.toDouble() ?? 0.0;

    final eyesOpen = ((blinkL + blinkR) * 0.5) < blinkThreshold;
    final isYawning = jawOpen >= yawnThreshold;

    double closedSeconds = 0.0;
    DriverFatigueLevel level = DriverFatigueLevel.normal;
    if (eyesOpen) {
      _closedSince = null;
      if (isYawning) level = DriverFatigueLevel.warning;
    } else {
      _closedSince ??= DateTime.now();
      closedSeconds =
          DateTime.now().difference(_closedSince!).inMilliseconds / 1000.0;
      level = closedSeconds >= drowsySeconds
          ? DriverFatigueLevel.high
          : DriverFatigueLevel.warning;
    }

    Rect? faceBox;
    final boxList = res['faceBox'] as List<dynamic>?;
    if (boxList != null && boxList.length == 4) {
      faceBox = Rect.fromLTRB(
        (boxList[0] as num).toDouble().clamp(0.0, 1.0),
        (boxList[1] as num).toDouble().clamp(0.0, 1.0),
        (boxList[2] as num).toDouble().clamp(0.0, 1.0),
        (boxList[3] as num).toDouble().clamp(0.0, 1.0),
      );
    }

    Offset? leftEye;
    final lList = res['leftEye'] as List<dynamic>?;
    if (lList != null && lList.length == 2) {
      leftEye = Offset(
        (lList[0] as num).toDouble().clamp(0.0, 1.0),
        (lList[1] as num).toDouble().clamp(0.0, 1.0),
      );
    }

    Offset? rightEye;
    final rList = res['rightEye'] as List<dynamic>?;
    if (rList != null && rList.length == 2) {
      rightEye = Offset(
        (rList[0] as num).toDouble().clamp(0.0, 1.0),
        (rList[1] as num).toDouble().clamp(0.0, 1.0),
      );
    }

    return DriverAnalysisResult(
      faceDetected: true,
      eyesOpen: eyesOpen,
      isYawning: isYawning,
      fatigueLevel: level,
      closedSeconds: closedSeconds,
      normalizedFaceBox: faceBox,
      leftEye: leftEye,
      rightEye: rightEye,
    );
  }

  Future<DriverAnalysisResult> _analyzeWithMlKit(
    CameraImage image,
    CameraDescription camera,
    int effectiveRot,
  ) async {
    final detector = _mlkitDetector;
    if (detector == null) return DriverAnalysisResult.initial;
    final rotation = InputImageRotationValue.fromRawValue(effectiveRot);
    if (rotation == null) return DriverAnalysisResult.initial;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return DriverAnalysisResult.initial;

    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final inputImage = InputImage.fromBytes(
      bytes: allBytes.done().buffer.asUint8List(),
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );

    final faces = await detector.processImage(inputImage);
    if (faces.isEmpty) {
      _closedSince = null;
      return const DriverAnalysisResult(
        faceDetected: false,
        eyesOpen: true,
        isYawning: false,
        fatigueLevel: DriverFatigueLevel.normal,
        closedSeconds: 0.0,
      );
    }

    final face = faces.first;
    final lp = face.leftEyeOpenProbability;
    final rp = face.rightEyeOpenProbability;
    final eyesOpen = (lp != null && rp != null)
        ? ((lp + rp) * 0.5) >= 0.40
        : true;

    double closedSeconds = 0.0;
    DriverFatigueLevel level = DriverFatigueLevel.normal;
    if (eyesOpen) {
      _closedSince = null;
    } else {
      _closedSince ??= DateTime.now();
      closedSeconds =
          DateTime.now().difference(_closedSince!).inMilliseconds / 1000.0;
      level = closedSeconds >= drowsySeconds
          ? DriverFatigueLevel.high
          : DriverFatigueLevel.warning;
    }

    final b = face.boundingBox;
    return DriverAnalysisResult(
      faceDetected: true,
      eyesOpen: eyesOpen,
      isYawning: false,
      fatigueLevel: level,
      closedSeconds: closedSeconds,
      normalizedFaceBox: Rect.fromLTRB(
        (b.left / image.width).clamp(0.0, 1.0),
        (b.top / image.height).clamp(0.0, 1.0),
        (b.right / image.width).clamp(0.0, 1.0),
        (b.bottom / image.height).clamp(0.0, 1.0),
      ),
    );
  }

  Future<void> dispose() async {
    await _mlkitDetector?.close();
  }
}
