import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

enum LaneStatus { normal, warningLeft, warningRight }

class LaneAnalysisResult {
  const LaneAnalysisResult({
    required this.status,
    required this.offsetRatio,
    required this.leftCurve,
    required this.rightCurve,
    required this.leftDetected,
    required this.rightDetected,
  });

  final LaneStatus status;
  final double offsetRatio; // -1.0 .. +1.0
  final List<Offset> leftCurve;
  final List<Offset> rightCurve;
  final bool leftDetected;
  final bool rightDetected;

  static final LaneAnalysisResult initial = LaneAnalysisResult(
    status: LaneStatus.normal,
    offsetRatio: 0.0,
    leftCurve: const [Offset(155 / 390, 0.60), Offset(60 / 390, 0.90)],
    rightCurve: const [Offset(235 / 390, 0.60), Offset(330 / 390, 0.90)],
    leftDetected: false,
    rightDetected: false,
  );
}

/// Pure-Dart port of tatsuyah's Advanced Lane Lines pipeline:
/// 1. Perspective Bird's-Eye View sampling of the road trapezoid
/// 2. Sobel-X gradient + HLS/YUV white & yellow color thresholding
/// 3. Bottom-half histogram + 9-window Sliding Window (`polyfit` deg=2)
/// 4. Unwarp back to display coordinates + temporal smoothing
class LaneAnalyzer {
  LaneAnalyzer({this.departureThreshold = 0.25});

  final double departureThreshold;

  List<Offset> _smoothLeft = LaneAnalysisResult.initial.leftCurve;
  List<Offset> _smoothRight = LaneAnalysisResult.initial.rightCurve;

  LaneAnalysisResult analyzeYuvFrame({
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
  }) {
    if (width < 32 || height < 32 || yBytes.isEmpty) {
      return LaneAnalysisResult.initial;
    }

    final effectiveRot =
        isLandscape ? (sensorOrientation - 90 + 360) % 360 : sensorOrientation;
    final hasUv =
        uBytes != null &&
        vBytes != null &&
        uvBytesPerRow != null &&
        uBytes.isNotEmpty &&
        vBytes.isNotEmpty;

    // 1. Sample Bird's-Eye View warped grid (100x72) directly from road trapezoid:
    // top: ny=0.58, nx in [0.36..0.64]; bottom: ny=0.90, nx in [0.12..0.90]
    const int warpW = 100;
    const int warpH = 72;
    final lum = Uint8List(warpW * warpH);
    final binary = Uint8List(warpW * warpH);

    for (int wy = 0; wy < warpH; wy++) {
      final ty = wy / (warpH - 1);
      final ny = 0.58 + 0.32 * ty;
      final leftEdge = 0.36 - 0.24 * ty;
      final rightEdge = 0.64 + 0.26 * ty;

      int rowSum = 0;
      for (int wx = 0; wx < warpW; wx++) {
        final tx = wx / (warpW - 1);
        final nx = leftEdge + (rightEdge - leftEdge) * tx;
        final (sx, sy) = _displayToSensor(
          nx: nx,
          ny: ny,
          width: width,
          height: height,
          sensorOrientation: effectiveRot,
        );
        final idx = sy * yBytesPerRow + sx;
        final yVal = (idx >= 0 && idx < yBytes.length) ? yBytes[idx] : 0;
        lum[wy * warpW + wx] = yVal;
        rowSum += yVal;

        if (hasUv) {
          final uvIdx = (sy >> 1) * uvBytesPerRow + (sx >> 1) * uvPixelStride;
          if (uvIdx >= 0 && uvIdx < uBytes.length && uvIdx < vBytes.length) {
            final u = uBytes[uvIdx];
            final v = vBytes[uvIdx];
            if (yVal > 95 && v > 136 && u < 118) {
              binary[wy * warpW + wx] = 1;
            }
          }
        }
      }

      final meanLum = rowSum / warpW;
      for (int wx = 2; wx < warpW - 2; wx++) {
        final i = wy * warpW + wx;
        final sobelX = (lum[i + 1] - lum[i - 1]).abs();
        if (lum[i] > meanLum + 24 && sobelX > 14) {
          binary[i] = 1;
        }
      }
    }

    // 2. Bottom-half histogram to find left & right bases
    final hist = List<int>.filled(warpW, 0);
    for (int wy = warpH ~/ 2; wy < warpH; wy++) {
      final rowBase = wy * warpW;
      for (int wx = 0; wx < warpW; wx++) {
        hist[wx] += binary[rowBase + wx];
      }
    }

    final midX = warpW ~/ 2;
    int leftBase = 0;
    int maxL = 0;
    for (int wx = 4; wx < midX; wx++) {
      if (hist[wx] > maxL) {
        maxL = hist[wx];
        leftBase = wx;
      }
    }
    int rightBase = midX;
    int maxR = 0;
    for (int wx = midX; wx < warpW - 4; wx++) {
      if (hist[wx] > maxR) {
        maxR = hist[wx];
        rightBase = wx;
      }
    }

    // 3. 9-window Sliding Window in Bird's-Eye space
    const int nWindows = 9;
    const int winH = warpH ~/ nWindows;
    const int margin = 12;
    const int minPix = 4;

    int curL = leftBase;
    int curR = rightBase;
    final leftWarpPts = <Offset>[];
    final rightWarpPts = <Offset>[];

    for (int wIdx = 0; wIdx < nWindows; wIdx++) {
      final yLow = warpH - (wIdx + 1) * winH;
      final yHigh = warpH - wIdx * winH;

      int sumLX = 0, countL = 0;
      int sumRX = 0, countR = 0;

      for (int wy = yLow; wy < yHigh; wy++) {
        final rowBase = wy * warpW;
        final lx0 = math.max(0, curL - margin);
        final lx1 = math.min(warpW - 1, curL + margin);
        for (int wx = lx0; wx <= lx1; wx++) {
          if (binary[rowBase + wx] == 1) {
            leftWarpPts.add(Offset(wx.toDouble(), wy.toDouble()));
            sumLX += wx;
            countL++;
          }
        }
        final rx0 = math.max(0, curR - margin);
        final rx1 = math.min(warpW - 1, curR + margin);
        for (int wx = rx0; wx <= rx1; wx++) {
          if (binary[rowBase + wx] == 1) {
            rightWarpPts.add(Offset(wx.toDouble(), wy.toDouble()));
            sumRX += wx;
            countR++;
          }
        }
      }

      if (countL > minPix) curL = (sumLX / countL).round();
      if (countR > minPix) curR = (sumRX / countR).round();
    }

    final leftFit = _fitAndUnwarp(leftWarpPts, warpW, warpH);
    final rightFit = _fitAndUnwarp(rightWarpPts, warpW, warpH);

    if (leftFit != null) _smoothLeft = _blend(_smoothLeft, leftFit);
    if (rightFit != null) _smoothRight = _blend(_smoothRight, rightFit);

    final leftBottomX = _smoothLeft.last.dx;
    final rightBottomX = _smoothRight.last.dx;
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
      leftCurve: _smoothLeft,
      rightCurve: _smoothRight,
      leftDetected: leftFit != null,
      rightDetected: rightFit != null,
    );
  }

  /// Fits degree-2 polynomial in Bird's-Eye space and unwarps 7 points to display space.
  List<Offset>? _fitAndUnwarp(List<Offset> warpPts, int warpW, int warpH) {
    if (warpPts.length < 10) return null;

    final quad = _fitQuadratic(warpPts);
    if (quad == null) return null;

    const int steps = 7;
    return List.generate(steps, (i) {
      final ty = i / (steps - 1);
      final wy = ty * (warpH - 1);
      final wx = (quad.$1 * wy * wy + quad.$2 * wy + quad.$3).clamp(
        0.0,
        (warpW - 1).toDouble(),
      );
      final tx = wx / (warpW - 1);
      final ny = 0.58 + 0.32 * ty;
      final leftEdge = 0.36 - 0.24 * ty;
      final rightEdge = 0.64 + 0.26 * ty;
      final nx = (leftEdge + (rightEdge - leftEdge) * tx).clamp(0.02, 0.98);
      return Offset(nx, ny);
    });
  }

  (double, double, double)? _fitQuadratic(List<Offset> pts) {
    double s0 = 0, s1 = 0, s2 = 0, s3 = 0, s4 = 0;
    double tx0 = 0, tx1 = 0, tx2 = 0;
    for (final p in pts) {
      final y = p.dy;
      final y2 = y * y;
      s0 += 1;
      s1 += y;
      s2 += y2;
      s3 += y2 * y;
      s4 += y2 * y2;
      tx0 += p.dx;
      tx1 += p.dx * y;
      tx2 += p.dx * y2;
    }
    final m = [
      [s4, s3, s2, tx2],
      [s3, s2, s1, tx1],
      [s2, s1, s0, tx0],
    ];
    for (int i = 0; i < 3; i++) {
      int maxRow = i;
      for (int k = i + 1; k < 3; k++) {
        if (m[k][i].abs() > m[maxRow][i].abs()) maxRow = k;
      }
      final tmp = m[i];
      m[i] = m[maxRow];
      m[maxRow] = tmp;
      if (m[i][i].abs() < 1e-9) return null;
      for (int k = i + 1; k < 3; k++) {
        final f = m[k][i] / m[i][i];
        for (int j = i; j < 4; j++) {
          m[k][j] -= f * m[i][j];
        }
      }
    }
    final x = List<double>.filled(3, 0);
    for (int i = 2; i >= 0; i--) {
      double sum = m[i][3];
      for (int j = i + 1; j < 3; j++) {
        sum -= m[i][j] * x[j];
      }
      x[i] = sum / m[i][i];
    }
    return (x[0], x[1], x[2]);
  }

  List<Offset> _blend(List<Offset> prev, List<Offset> next) {
    if (prev.length != next.length) return next;
    return List.generate(next.length, (i) {
      final delta = (next[i].dx - prev[i].dx).abs();
      if (delta < 0.012) return prev[i];
      return Offset(0.75 * prev[i].dx + 0.25 * next[i].dx, next[i].dy);
    });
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
}
