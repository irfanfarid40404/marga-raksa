import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';

enum VehicleProximity { none, safe, close }

class DetectedVehicle {
  const DetectedVehicle({
    required this.box,
    required this.label,
    required this.confidence,
    required this.proximity,
  });

  /// Normalized 0..1 in display space
  final Rect box;
  final String label;
  final double confidence;
  final VehicleProximity proximity;
}

/// Real-time on-device vehicle detector backed by the COCO-trained
/// `ssd_mobilenet_v1_coco.tflite` dataset model via ML Kit Object Detection.
class VehicleDetector {
  static const String _assetPath = 'assets/models/ssd_mobilenet_v1_coco.tflite';
  static const Map<String, String> _vehicleLabels = {
    'car': 'Mobil',
    'motorcycle': 'Motor',
    'bus': 'Bus',
    'truck': 'Truk',
    'bicycle': 'Sepeda',
    'train': 'Kereta',
  };

  ObjectDetector? _detector;
  bool _initializing = false;

  Future<void> init() async {
    if (_detector != null || _initializing) return;
    _initializing = true;
    try {
      final modelFile = File(
        '${Directory.systemTemp.path}/ssd_mobilenet_v1_coco.tflite',
      );
      if (!await modelFile.exists() || await modelFile.length() == 0) {
        final byteData = await rootBundle.load(_assetPath);
        await modelFile.writeAsBytes(
          byteData.buffer.asUint8List(
            byteData.offsetInBytes,
            byteData.lengthInBytes,
          ),
          flush: true,
        );
      }

      _detector = ObjectDetector(
        options: LocalObjectDetectorOptions(
          mode: DetectionMode.stream,
          modelPath: modelFile.path,
          classifyObjects: true,
          multipleObjects: true,
        ),
      );
    } catch (_) {
      _detector = null;
    } finally {
      _initializing = false;
    }
  }

  Future<List<DetectedVehicle>> detectFromFilePath(
    String filePath,
    int imageWidth,
    int imageHeight,
  ) async {
    if (_detector == null) {
      await init();
      if (_detector == null) return const [];
    }
    try {
      final inputImage = InputImage.fromFilePath(filePath);
      final objects = await _detector!.processImage(inputImage);
      return _parseObjects(objects, imageWidth.toDouble(), imageHeight.toDouble());
    } catch (_) {
      return const [];
    }
  }

  Future<List<DetectedVehicle>> detectFromCameraImage(
    CameraImage image,
    CameraDescription camera, {
    bool isLandscape = false,
  }) async {
    if (_detector == null) {
      await init();
      if (_detector == null) return const [];
    }

    try {
      final inputImage = _toInputImage(
        image,
        camera,
        isLandscape: isLandscape,
      );
      if (inputImage == null) return const [];

      final objects = await _detector!.processImage(inputImage);
      if (objects.isEmpty) return const [];

      final effectiveRot = isLandscape
          ? (camera.sensorOrientation - 90 + 360) % 360
          : camera.sensorOrientation;
      final isRotated = effectiveRot == 90 || effectiveRot == 270;
      final displayW = (isRotated ? image.height : image.width).toDouble();
      final displayH = (isRotated ? image.width : image.height).toDouble();

      return _parseObjects(objects, displayW, displayH);
    } catch (_) {
      return const [];
    }
  }

  List<DetectedVehicle> _parseObjects(
    List<DetectedObject> objects,
    double displayW,
    double displayH,
  ) {
    if (objects.isEmpty) return const [];
    final results = <DetectedVehicle>[];
    for (final obj in objects) {
      String matchedLabel = 'Kendaraan';
      double bestConf = 0.0;

      for (final lbl in obj.labels) {
        final lower = lbl.text.toLowerCase();
        final indonesian = _vehicleLabels[lower];
        if (indonesian != null && lbl.confidence >= 0.30) {
          if (lbl.confidence > bestConf) {
            bestConf = lbl.confidence;
            matchedLabel = indonesian;
          }
        }
      }

      if (bestConf == 0.0) continue;

      final b = obj.boundingBox;
      final normBox = Rect.fromLTRB(
        (b.left / displayW).clamp(0.0, 1.0),
        (b.top / displayH).clamp(0.0, 1.0),
        (b.right / displayW).clamp(0.0, 1.0),
        (b.bottom / displayH).clamp(0.0, 1.0),
      );

      final proximity = normBox.width >= 0.30 || normBox.bottom >= 0.65
          ? VehicleProximity.close
          : VehicleProximity.safe;

      results.add(
        DetectedVehicle(
          box: normBox,
          label: matchedLabel,
          confidence: bestConf,
          proximity: proximity,
        ),
      );
    }
    return results;
  }

  InputImage? _toInputImage(
    CameraImage image,
    CameraDescription camera, {
    bool isLandscape = false,
  }) {
    final effectiveRot = isLandscape
        ? (camera.sensorOrientation - 90 + 360) % 360
        : camera.sensorOrientation;
    final rotation = InputImageRotationValue.fromRawValue(effectiveRot);
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      if (!Platform.isAndroid || image.planes.isEmpty) return null;
    }

    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format ?? InputImageFormat.nv21,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  Future<void> dispose() async {
    await _detector?.close();
    _detector = null;
  }
}
