import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'lane_analyzer.dart';

/// On-device pixel-level Lane Segmentation Detector using
/// `assets/models/lane_unet_int8.onnx` (U-Net ResNet34, 95.1% TuSimple accuracy).
///
/// Input:  [1, 3, 288, 512] float32 NCHW RGB in [0, 1]
/// Output: [1, 5, 288, 512] softmax probabilities:
///         0=bg, 1=outer-left, 2=ego-left, 3=ego-right, 4=outer-right
class UnetLaneDetector {
  static const String _modelAsset = 'assets/models/lane_unet_int8.onnx';
  static const int _inW = 512;
  static const int _inH = 288;
  static const int _planeSize = _inH * _inW;

  OrtSession? _session;
  String? _inputName;
  bool _initializing = false;

  late final Float32List _inputFlat = Float32List(1 * 3 * _inH * _inW);

  Future<void> init() async {
    if (_session != null || _initializing) return;
    _initializing = true;
    try {
      final session = await OnnxRuntime().createSessionFromAsset(_modelAsset);
      _session = session;
      _inputName = session.inputNames.first;
    } catch (_) {
      _session = null;
      _inputName = null;
    } finally {
      _initializing = false;
    }
  }

  Future<LaneAnalysisResult?> detectFromYuv({
    required Uint8List yBytes,
    required int width,
    required int height,
    required int yBytesPerRow,
    required int sensorOrientation,
    bool isLandscape = false,
    Uint8List? uBytes,
    Uint8List? vBytes,
    int? uvBytesPerRow,
    int uvPixelStride = 1,
    double departureThreshold = 0.25,
  }) async {
    final session = _session;
    final inputName = _inputName;
    if (session == null ||
        inputName == null ||
        width < 32 ||
        height < 32 ||
        yBytes.isEmpty) {
      return null;
    }

    final effectiveRot =
        isLandscape ? (sensorOrientation - 90 + 360) % 360 : sensorOrientation;
    final hasUv =
        uBytes != null &&
        vBytes != null &&
        uvBytesPerRow != null &&
        uBytes.isNotEmpty &&
        vBytes.isNotEmpty;

    // Fill [1, 3, 288, 512] NCHW RGB in [0, 1] directly from YUV420
    for (int dy = 0; dy < _inH; dy++) {
      final ny = dy / (_inH - 1);
      final rowBase = dy * _inW;
      for (int dx = 0; dx < _inW; dx++) {
        final nx = dx / (_inW - 1);
        final (sx, sy) = _displayToSensor(
          nx: nx,
          ny: ny,
          width: width,
          height: height,
          sensorOrientation: effectiveRot,
        );
        final yIdx = sy * yBytesPerRow + sx;
        final yVal =
            (yIdx >= 0 && yIdx < yBytes.length) ? yBytes[yIdx].toDouble() : 0.0;

        double r = yVal;
        double g = yVal;
        double b = yVal;
        if (hasUv) {
          final uvIdx = (sy >> 1) * uvBytesPerRow + (sx >> 1) * uvPixelStride;
          if (uvIdx >= 0 && uvIdx < uBytes.length && uvIdx < vBytes.length) {
            final u = uBytes[uvIdx].toDouble() - 128.0;
            final v = vBytes[uvIdx].toDouble() - 128.0;
            r = (yVal + 1.402 * v).clamp(0.0, 255.0);
            g = (yVal - 0.344136 * u - 0.714136 * v).clamp(0.0, 255.0);
            b = (yVal + 1.772 * u).clamp(0.0, 255.0);
          }
        }

        final p = rowBase + dx;
        _inputFlat[p] = r / 255.0;
        _inputFlat[_planeSize + p] = g / 255.0;
        _inputFlat[2 * _planeSize + p] = b / 255.0;
      }
    }

    OrtValue? inputOrt;
    Map<String, OrtValue>? outputs;
    try {
      inputOrt = await OrtValue.fromList(_inputFlat, [1, 3, _inH, _inW]);
      outputs = await session.run({inputName: inputOrt});
      final flat = await outputs.values.first.asFlattenedList();
      return _decodeOutput(flat, departureThreshold);
    } catch (_) {
      return null;
    } finally {
      await inputOrt?.dispose();
      if (outputs != null) {
        for (final v in outputs.values) {
          await v.dispose();
        }
      }
    }
  }

  /// Runs U-Net lane segmentation on raw RGBA bytes (e.g. from `assets/jalan_frames`).
  Future<LaneAnalysisResult?> detectFromRgba({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
    double departureThreshold = 0.25,
  }) async {
    final session = _session;
    final inputName = _inputName;
    if (session == null ||
        inputName == null ||
        width < 32 ||
        height < 32 ||
        rgbaBytes.length < width * height * 4) {
      return null;
    }

    for (int dy = 0; dy < _inH; dy++) {
      final sy = ((dy / (_inH - 1)) * (height - 1)).round().clamp(0, height - 1);
      final rowBase = dy * _inW;
      for (int dx = 0; dx < _inW; dx++) {
        final sx = ((dx / (_inW - 1)) * (width - 1)).round().clamp(0, width - 1);
        final rgbaIdx = (sy * width + sx) * 4;
        final p = rowBase + dx;
        _inputFlat[p] = rgbaBytes[rgbaIdx] / 255.0;
        _inputFlat[_planeSize + p] = rgbaBytes[rgbaIdx + 1] / 255.0;
        _inputFlat[2 * _planeSize + p] = rgbaBytes[rgbaIdx + 2] / 255.0;
      }
    }

    OrtValue? inputOrt;
    Map<String, OrtValue>? outputs;
    try {
      inputOrt = await OrtValue.fromList(_inputFlat, [1, 3, _inH, _inW]);
      outputs = await session.run({inputName: inputOrt});
      final flat = await outputs.values.first.asFlattenedList();
      return _decodeOutput(flat, departureThreshold);
    } catch (_) {
      return null;
    } finally {
      await inputOrt?.dispose();
      if (outputs != null) {
        for (final v in outputs.values) {
          await v.dispose();
        }
      }
    }
  }

  LaneAnalysisResult _decodeOutput(
    List<dynamic> flat,
    double departureThreshold,
  ) {
    final egoLeft = _extractCurve(flat, classIdx: 2);
    final egoRight = _extractCurve(flat, classIdx: 3);
    final outerLeft = _extractCurve(flat, classIdx: 1);
    final outerRight = _extractCurve(flat, classIdx: 4);

    final leftCurve =
        egoLeft ?? outerLeft ?? LaneAnalysisResult.initial.leftCurve;
    final rightCurve =
        egoRight ?? outerRight ?? LaneAnalysisResult.initial.rightCurve;

    final leftDetected = egoLeft != null || outerLeft != null;
    final rightDetected = egoRight != null || outerRight != null;

    final leftBottomX = leftCurve.last.dx;
    final rightBottomX = rightCurve.last.dx;
    final laneCenter = (leftBottomX + rightBottomX) * 0.5;
    final halfWidth = math.max((rightBottomX - leftBottomX) * 0.5, 0.15);
    final offsetRatio = ((0.5 - laneCenter) / halfWidth).clamp(-1.0, 1.0);

    final LaneStatus status;
    if (offsetRatio > departureThreshold) {
      status = LaneStatus.warningRight;
    } else if (offsetRatio < -departureThreshold) {
      status = LaneStatus.warningLeft;
    } else {
      status = LaneStatus.normal;
    }

    return LaneAnalysisResult(
      status: status,
      offsetRatio: offsetRatio,
      leftCurve: leftCurve,
      rightCurve: rightCurve,
      leftDetected: leftDetected,
      rightDetected: rightDetected,
    );
  }

  List<Offset>? _extractCurve(List<dynamic> flat, {required int classIdx}) {
    final classBase = classIdx * _planeSize;
    if (classBase + _planeSize > flat.length) return null;

    final pts = <Offset>[];
    for (int r = 85; r < _inH - 3; r += 5) {
      final rowBase = classBase + r * _inW;
      int peakC = -1;
      double maxP = 0.08;
      for (int c = 0; c < _inW; c++) {
        final p = (flat[rowBase + c] as num).toDouble();
        if (p > maxP) {
          maxP = p;
          peakC = c;
        }
      }
      if (peakC == -1) continue;

      final c0 = math.max(0, peakC - 6);
      final c1 = math.min(_inW - 1, peakC + 6);
      double wSum = 0.0;
      double xSum = 0.0;
      for (int c = c0; c <= c1; c++) {
        final w = (flat[rowBase + c] as num).toDouble();
        wSum += w;
        xSum += c * w;
      }
      if (wSum <= 0) continue;

      final normX = (xSum / wSum / _inW).clamp(0.01, 0.99);
      final normY = (r / _inH).clamp(0.35, 0.99);
      pts.add(Offset(normX, normY));
    }

    if (pts.length < 4) return null;
    return pts;
  }

  (int, int) _displayToSensor({
    required double nx,
    required double ny,
    required int width,
    required int height,
    required int sensorOrientation,
  }) {
    final double u;
    final double v;
    switch (sensorOrientation) {
      case 90:
        u = ny;
        v = 1.0 - nx;
        break;
      case 180:
        u = 1.0 - nx;
        v = 1.0 - ny;
        break;
      case 270:
        u = 1.0 - ny;
        v = nx;
        break;
      default:
        u = nx;
        v = ny;
    }
    final sx = (u * (width - 1)).round().clamp(0, width - 1);
    final sy = (v * (height - 1)).round().clamp(0, height - 1);
    return (sx, sy);
  }

  Future<void> dispose() async {
    await _session?.close();
    _session = null;
    _inputName = null;
  }
}
