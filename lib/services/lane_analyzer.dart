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
    this.outerRightCurve = const [],
    this.outerRightDetected = false,
  });

  final LaneStatus status;
  final double offsetRatio; // -1.0 .. +1.0
  final List<Offset> leftCurve; // Batas kiri jalur (L)
  final List<Offset> rightCurve; // Marka tengah / batas kanan jalur ego (M)
  final List<Offset> outerRightCurve; // Tepi kanan jalur kanan (R)
  final bool leftDetected;
  final bool rightDetected;
  final bool outerRightDetected;

  static final LaneAnalysisResult initial = LaneAnalysisResult(
    status: LaneStatus.normal,
    offsetRatio: 0.0,
    leftCurve: const [Offset(0.45, 0.54), Offset(0.32, 0.88)],
    rightCurve: const [Offset(0.55, 0.54), Offset(0.72, 0.88)],
    leftDetected: false,
    rightDetected: false,
  );
}

class _Parabola {
  const _Parabola(this.a, this.b, this.c);
  final double a;
  final double b;
  final double c;

  double eval(double t) => (a * t + b) * t + c;

  _Parabola lerp(_Parabola target, double alpha) {
    return _Parabola(
      a + (target.a - a) * alpha,
      b + (target.b - b) * alpha,
      c + (target.c - c) * alpha,
    );
  }
}

class _LanePoint {
  const _LanePoint(this.t, this.nx, this.weight, this.isYellow);
  final double t;
  final double nx;
  final double weight;
  final bool isYellow;
}

class _ScoredParabola {
  const _ScoredParabola(this.parabola, this.score, this.yellowRatio);
  final _Parabola parabola;
  final double score;
  final double yellowRatio;
}

/// Implementasi presisi algoritma deteksi jalur `finanrl/road-detection1`:
/// 1. ROI ny = 0.52 .. 0.88 (menghindari kap mobil & langit)
/// 2. Segmentasi koridor aspal adaptif (CIELAB-like) dari tengah jalan ke luar
/// 3. Ekstraksi marka putih & kuning berbasis minimum-baseline ridge filter (tahan bayangan & garis ganda)
/// 4. Pencarian kandidat parabola (RANSAC-seed + Huber IRLS) tanpa asumsi kemiringan tetap (akurat di tikungan)
/// 5. Pemilihan pasangan garis L-M(-R) yang konsisten & EMA temporal
class LaneAnalyzer {
  LaneAnalyzer({this.departureThreshold = 0.25});

  final double departureThreshold;

  static const int _gridW = 224;
  static const int _gridH = 80;
  static const double _roiTop = 0.52;
  static const double _roiBottom = 0.88;
  static const int _curveSteps = 12;

  _Parabola? _emaLeft;
  _Parabola? _emaMid;
  _Parabola? _emaRight;
  double _learnedLaneWidthBottom = 0.36;
  double _learnedLaneWidthTop = 0.08;

  final Float32List _lBuf = Float32List(_gridW * _gridH);
  final Float32List _aBuf = Float32List(_gridW * _gridH);
  final Float32List _bBuf = Float32List(_gridW * _gridH);
  final Uint8List _asphaltMask = Uint8List(_gridW * _gridH);
  final Uint8List _markaMask = Uint8List(_gridW * _gridH);
  final Uint8List _yellowMask = Uint8List(_gridW * _gridH);

  void reset() {
    _emaLeft = null;
    _emaMid = null;
    _emaRight = null;
  }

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

    for (int gy = 0; gy < _gridH; gy++) {
      final ny = _roiTop + (_roiBottom - _roiTop) * (gy / (_gridH - 1));
      final rowOff = gy * _gridW;
      for (int gx = 0; gx < _gridW; gx++) {
        final nx = gx / (_gridW - 1);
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
        _storeLabApprox(rowOff + gx, r, g, b);
      }
    }

    return _processGrid();
  }

  LaneAnalysisResult analyzeRgbaFrame({
    required Uint8List rgbaBytes,
    required int width,
    required int height,
  }) {
    if (width < 32 || height < 32 || rgbaBytes.length < width * height * 4) {
      return LaneAnalysisResult.initial;
    }

    for (int gy = 0; gy < _gridH; gy++) {
      final ny = _roiTop + (_roiBottom - _roiTop) * (gy / (_gridH - 1));
      final sy = (ny * (height - 1)).round().clamp(0, height - 1);
      final rowOff = gy * _gridW;
      for (int gx = 0; gx < _gridW; gx++) {
        final nx = gx / (_gridW - 1);
        final sx = (nx * (width - 1)).round().clamp(0, width - 1);
        final idx = (sy * width + sx) * 4;
        _storeLabApprox(
          rowOff + gx,
          rgbaBytes[idx].toDouble(),
          rgbaBytes[idx + 1].toDouble(),
          rgbaBytes[idx + 2].toDouble(),
        );
      }
    }

    return _processGrid();
  }

  void _storeLabApprox(int idx, double r, double g, double b) {
    final l = 0.299 * r + 0.587 * g + 0.114 * b;
    final a = 128.0 + (r - g) * 0.50;
    final bCh = 128.0 + ((r + g) * 0.5 - b) * 0.55;
    _lBuf[idx] = l;
    _aBuf[idx] = a.clamp(0.0, 255.0);
    _bBuf[idx] = bCh.clamp(0.0, 255.0);
  }

  LaneAnalysisResult _processGrid() {
    // 1. Sample asphalt reference directly ahead of the vehicle
    double aSum = 0.0;
    double bSum = 0.0;
    double lSum = 0.0;
    int refCount = 0;
    final yRefStart = (_gridH * 0.55).round();
    final yRefEnd = (_gridH * 0.90).round();
    final xRefStart = (_gridW * 0.38).round();
    final xRefEnd = (_gridW * 0.65).round();

    for (int gy = yRefStart; gy < yRefEnd; gy++) {
      final rowOff = gy * _gridW;
      for (int gx = xRefStart; gx < xRefEnd; gx++) {
        final idx = rowOff + gx;
        final l = _lBuf[idx];
        final a = _aBuf[idx];
        final b = _bBuf[idx];
        if (l > 30 && l < 175 && a >= 118 && a <= 140 && b >= 114 && b <= 142) {
          aSum += a;
          bSum += b;
          lSum += l;
          refCount++;
        }
      }
    }

    final aMed = refCount > 20 ? aSum / refCount : 128.0;
    final bMed = refCount > 20 ? bSum / refCount : 128.0;
    final lMed = refCount > 20 ? lSum / refCount : 95.0;

    // 2. Build asphalt mask & contiguous road corridor expanding from center outward
    _asphaltMask.fillRange(0, _asphaltMask.length, 0);
    for (int i = 0; i < _gridW * _gridH; i++) {
      final l = _lBuf[i];
      final a = _aBuf[i];
      final b = _bBuf[i];
      final isAsphalt =
          l > 26 &&
          (a - aMed).abs() <= 13.0 &&
          (b - bMed).abs() <= 18.0;
      final isMarkaLike =
          l > (lMed + 16.0) &&
          (a - aMed).abs() <= 16.0 &&
          (b - bMed).abs() <= 36.0;
      if (isAsphalt || isMarkaLike) {
        _asphaltMask[i] = 1;
      }
    }

    final rowLeftBound = Int32List(_gridH);
    final rowRightBound = Int32List(_gridH);
    int seedCenter = _gridW ~/ 2;

    // Scan bottom-up so road center tracks curves smoothly
    for (int gy = _gridH - 1; gy >= 0; gy--) {
      final rowOff = gy * _gridW;
      // Find nearest asphalt pixel to seedCenter
      int cx = seedCenter;
      if (_asphaltMask[rowOff + cx] == 0) {
        for (int d = 1; d < _gridW ~/ 2; d++) {
          if (cx - d >= 0 && _asphaltMask[rowOff + cx - d] == 1) {
            cx = cx - d;
            break;
          }
          if (cx + d < _gridW && _asphaltMask[rowOff + cx + d] == 1) {
            cx = cx + d;
            break;
          }
        }
      }

      // Expand left allowing small marking/shadow gaps (up to 7 px)
      int lBound = cx;
      int gap = 0;
      for (int gx = cx; gx >= 0; gx--) {
        if (_asphaltMask[rowOff + gx] == 1) {
          lBound = gx;
          gap = 0;
        } else {
          gap++;
          if (gap > 7) break;
        }
      }

      // Expand right allowing small marking/shadow gaps (up to 7 px)
      int rBound = cx;
      gap = 0;
      for (int gx = cx; gx < _gridW; gx++) {
        if (_asphaltMask[rowOff + gx] == 1) {
          rBound = gx;
          gap = 0;
        } else {
          gap++;
          if (gap > 7) break;
        }
      }

      rowLeftBound[gy] = lBound;
      rowRightBound[gy] = rBound;
      if (rBound - lBound > 20) {
        seedCenter = ((lBound + rBound) >> 1).clamp(20, _gridW - 20);
      }
    }

    // 3. Extract lane markings with two-sided minimum-baseline ridge filter
    _markaMask.fillRange(0, _markaMask.length, 0);
    _yellowMask.fillRange(0, _yellowMask.length, 0);
    final candidates = <_LanePoint>[];

    for (int gy = 1; gy < _gridH - 1; gy++) {
      final t = gy / (_gridH - 1);
      final rowOff = gy * _gridW;
      final minX = math.max(8, rowLeftBound[gy] + 1);
      final maxX = math.min(_gridW - 9, rowRightBound[gy] - 1);
      if (maxX <= minX) continue;

      for (int gx = minX; gx <= maxX; gx++) {
        final idx = rowOff + gx;
        final l = _lBuf[idx];
        final b = _bBuf[idx];

        // Minimum dark asphalt baseline on left & right (works even for double lines!)
        double leftMin = 255.0;
        double rightMin = 255.0;
        for (int k = 3; k <= 8; k++) {
          if (_lBuf[idx - k] < leftMin) leftMin = _lBuf[idx - k];
          if (_lBuf[idx + k] < rightMin) rightMin = _lBuf[idx + k];
        }

        final contrast = math.min(l - leftMin, l - rightMin);
        final isWhite =
            contrast > 13.0 && l > math.max(105.0, lMed + 14.0);
        final isYellow =
            (b - bMed) > 12.0 &&
            contrast > 6.0 &&
            l > math.max(70.0, lMed * 0.80);

        if (isWhite || isYellow) {
          _markaMask[idx] = 1;
          if (isYellow) _yellowMask[idx] = 1;
        }
      }

      // Merge runs separated by <= 3 px (merges double-line pairs cleanly)
      final rowPts = <_LanePoint>[];
      int gx = minX;
      while (gx <= maxX) {
        if (_markaMask[rowOff + gx] == 0) {
          gx++;
          continue;
        }
        final startX = gx;
        int yellowCount = 0;
        int gap = 0;
        int endX = gx;
        while (gx <= maxX) {
          if (_markaMask[rowOff + gx] == 1) {
            if (_yellowMask[rowOff + gx] == 1) yellowCount++;
            endX = gx;
            gap = 0;
          } else {
            gap++;
            if (gap > 3) break;
          }
          gx++;
        }
        final runWidth = endX - startX + 1;
        final maxRun = (5.0 + 10.0 * t).round();
        if (runWidth >= 1 && runWidth <= maxRun) {
          final cx = (startX + endX) * 0.5;
          final nx = cx / (_gridW - 1);
          final isYellow = yellowCount >= 1;
          rowPts.add(_LanePoint(t, nx, isYellow ? 1.4 : 1.0, isYellow));
        }
      }
      candidates.addAll(rowPts);
    }

    // 4. Find top distinct parabola candidates using RANSAC-style multi-seed search
    final foundCurves = _findDistinctParabolas(candidates);

    _Parabola? fitL;
    _Parabola? fitM;
    _Parabola? fitR;

    // Assign found curves to Left (L), Mid (M), and Right (R)
    // First, try matching against temporal priors if we have them
    if (_emaLeft != null && _emaMid != null && foundCurves.isNotEmpty) {
      fitL = _pickClosest(foundCurves, _emaLeft!, maxDist: 0.085);
      fitM = _pickClosest(foundCurves, _emaMid!, maxDist: 0.085, exclude: fitL);
      if (fitL != null && fitM != null && _emaRight != null) {
        fitR = _pickClosest(
          foundCurves,
          _emaRight!,
          maxDist: 0.09,
          exclude: fitM,
          exclude2: fitL,
        );
      }
    }

    // Bootstrap / re-acquire best non-crossing (L, M) pair if needed
    if (fitL == null || fitM == null) {
      final pair = _pickBestPair(foundCurves);
      if (pair != null) {
        fitL ??= pair.$1;
        fitM ??= pair.$2;
        if (pair.$3 != null) fitR ??= pair.$3;
      } else if (foundCurves.isNotEmpty) {
        // Single line fallback
        final single = foundCurves.first.parabola;
        if (single.eval(0.85) < 0.52) {
          fitL ??= single;
        } else {
          fitM ??= single;
        }
      }
    }

    final leftDetected = fitL != null;
    final midDetected = fitM != null;
    bool rightDetected = fitR != null;

    // Derive missing partner using learned perspective width
    if (fitL != null && fitM != null) {
      final wBot = fitM.eval(0.92) - fitL.eval(0.92);
      final wTop = fitM.eval(0.12) - fitL.eval(0.12);
      if (wBot >= 0.16 && wBot <= 0.80 && wTop >= 0.03 && wTop <= 0.42) {
        _learnedLaneWidthBottom =
            _learnedLaneWidthBottom * 0.82 + wBot * 0.18;
        _learnedLaneWidthTop = _learnedLaneWidthTop * 0.82 + wTop * 0.18;
      }
    } else if (fitL != null && fitM == null) {
      fitM = _derivePartner(
        fitL,
        topDelta: _learnedLaneWidthTop,
        botDelta: _learnedLaneWidthBottom,
      );
    } else if (fitM != null && fitL == null) {
      fitL = _derivePartner(
        fitM,
        topDelta: -_learnedLaneWidthTop,
        botDelta: -_learnedLaneWidthBottom,
      );
    }

    if (fitM != null && fitR != null) {
      final wRBot = fitR.eval(0.92) - fitM.eval(0.92);
      final wRTop = fitR.eval(0.12) - fitM.eval(0.12);
      if (wRBot < 0.12 || wRBot > 0.70 || wRTop < 0.01 || wRTop > 0.40) {
        fitR = null;
        rightDetected = false;
      }
    }

    // 5. Temporal EMA smoothing
    if (fitL != null) {
      _emaLeft = _emaLeft == null
          ? fitL
          : _emaLeft!.lerp(fitL, leftDetected ? 0.42 : 0.18);
    }
    if (fitM != null) {
      _emaMid = _emaMid == null
          ? fitM
          : _emaMid!.lerp(fitM, midDetected ? 0.42 : 0.18);
    }
    if (fitR != null) {
      _emaRight = _emaRight == null
          ? fitR
          : _emaRight!.lerp(fitR, rightDetected ? 0.35 : 0.15);
    } else if (!rightDetected) {
      _emaRight = null;
    }

    final activeL = _emaLeft ?? const _Parabola(0.0, -0.16, 0.45);
    final activeM = _emaMid ?? const _Parabola(0.0, 0.20, 0.55);
    final activeR = _emaRight;

    final leftCurve = _sampleCurve(activeL);
    final midCurve = _sampleCurve(activeM);
    final rightCurve =
        activeR != null ? _sampleCurve(activeR) : const <Offset>[];

    final botL = activeL.eval(0.92);
    final botM = activeM.eval(0.92);
    final laneCenter = (botL + botM) * 0.5;
    final halfWidth = ((botM - botL) * 0.5).clamp(0.08, 0.50);
    final offsetRatio = ((0.50 - laneCenter) / halfWidth).clamp(-1.0, 1.0);

    var status = LaneStatus.normal;
    if (leftDetected || midDetected) {
      if (offsetRatio < -departureThreshold) {
        status = LaneStatus.warningLeft;
      } else if (offsetRatio > departureThreshold) {
        status = LaneStatus.warningRight;
      }
    }

    return LaneAnalysisResult(
      status: status,
      offsetRatio: offsetRatio,
      leftCurve: leftCurve,
      rightCurve: midCurve,
      outerRightCurve: rightCurve,
      leftDetected: leftDetected,
      rightDetected: midDetected,
      outerRightDetected: activeR != null && rightDetected,
    );
  }

  /// Finds up to 4 distinct well-supported parabolas from candidate points.
  List<_ScoredParabola> _findDistinctParabolas(List<_LanePoint> allPts) {
    if (allPts.length < 4) return const [];
    final remaining = List<_LanePoint>.from(allPts);
    final results = <_ScoredParabola>[];

    for (int k = 0; k < 4; k++) {
      if (remaining.length < 4) break;
      final best = _findSingleBestParabola(remaining);
      if (best == null) break;
      results.add(best);
      remaining.removeWhere(
        (p) => (p.nx - best.parabola.eval(p.t)).abs() < 0.024,
      );
    }
    return results;
  }

  _ScoredParabola? _findSingleBestParabola(List<_LanePoint> pts) {
    // Generate candidate line seeds from pairs of points separated in t
    final seeds = <_Parabola>[];
    if (_emaLeft != null) seeds.add(_emaLeft!);
    if (_emaMid != null) seeds.add(_emaMid!);
    if (_emaRight != null) seeds.add(_emaRight!);

    final step = math.max(1, pts.length ~/ 32);
    for (int i = 0; i < pts.length; i += step) {
      final p1 = pts[i];
      for (int j = i + step; j < pts.length; j += step) {
        final p2 = pts[j];
        final dt = p2.t - p1.t;
        if (dt.abs() < 0.14) continue;
        final b = (p2.nx - p1.nx) / dt;
        if (b.abs() > 1.8) continue;
        final c = p1.nx - b * p1.t;
        seeds.add(_Parabola(0.0, b, c));
      }
    }

    _Parabola? bestSeed;
    double bestScore = 0.0;

    for (final s in seeds) {
      double score = 0.0;
      for (final p in pts) {
        final err = (p.nx - s.eval(p.t)).abs();
        if (err < 0.026) {
          score += p.weight * (err < 0.013 ? 1.3 : 1.0);
        }
      }
      if (score > bestScore) {
        bestScore = score;
        bestSeed = s;
      }
    }

    if (bestSeed == null || bestScore < 4.0) return null;

    // Collect inliers & refine with Huber IRLS quadratic fit
    final inliers = pts
        .where((p) => (p.nx - bestSeed!.eval(p.t)).abs() < 0.022)
        .toList();
    final refined = _fitParabolaIrls(inliers) ?? bestSeed;

    double finalScore = 0.0;
    int yellowHits = 0;
    int hits = 0;
    for (final p in pts) {
      final err = (p.nx - refined.eval(p.t)).abs();
      if (err < 0.028) {
        finalScore += p.weight;
        hits++;
        if (p.isYellow) yellowHits++;
      }
    }
    if (hits < 4) return null;
    return _ScoredParabola(refined, finalScore, yellowHits / hits);
  }

  _Parabola? _pickClosest(
    List<_ScoredParabola> curves,
    _Parabola target, {
    required double maxDist,
    _Parabola? exclude,
    _Parabola? exclude2,
  }) {
    _Parabola? best;
    double bestD = maxDist;
    for (final c in curves) {
      if (exclude != null && identical(c.parabola, exclude)) continue;
      if (exclude2 != null && identical(c.parabola, exclude2)) continue;
      final d = _curveDist(c.parabola, target);
      if (d < bestD) {
        bestD = d;
        best = c.parabola;
      }
    }
    return best;
  }

  (_Parabola, _Parabola, _Parabola?)? _pickBestPair(
    List<_ScoredParabola> curves,
  ) {
    if (curves.length < 2) return null;
    double bestRank = -1.0;
    (_Parabola, _Parabola, _Parabola?)? best;

    for (int i = 0; i < curves.length; i++) {
      for (int j = 0; j < curves.length; j++) {
        if (i == j) continue;
        final l = curves[i].parabola;
        final m = curves[j].parabola;
        // Must not cross, must converge toward horizon, and have plausible single-lane width
        final wTop = m.eval(0.12) - l.eval(0.12);
        final wMid = m.eval(0.50) - l.eval(0.50);
        final wBot = m.eval(0.92) - l.eval(0.92);
        if (wTop < 0.02 || wMid < 0.08 || wBot < 0.16 || wBot > 0.68) {
          continue;
        }
        // Perspective check: lane should be wider at bottom than at top
        if (wTop > wBot * 0.90) continue;

        // Ego lane should contain or be close to bottom center (0.50)
        final botL = l.eval(0.92);
        final botM = m.eval(0.92);
        if (botL > 0.78 || botM < 0.30) continue;

        // Prefer single-lane width (~0.25..0.52) over spanning 2 full lanes (>0.56)
        final widthBonus = (wBot >= 0.22 && wBot <= 0.54) ? 12.0 : 0.0;
        final rank = curves[i].score + curves[j].score + widthBonus;
        if (rank > bestRank) {
          bestRank = rank;
          _Parabola? r;
          for (int k = 0; k < curves.length; k++) {
            if (k == i || k == j) continue;
            final cand = curves[k].parabola;
            if (cand.eval(0.12) > m.eval(0.12) + 0.02 &&
                cand.eval(0.92) > m.eval(0.92) + 0.14) {
              r = cand;
              break;
            }
          }
          best = (l, m, r);
        }
      }
    }
    return best;
  }

  double _curveDist(_Parabola a, _Parabola b) {
    return ((a.eval(0.15) - b.eval(0.15)).abs() +
            (a.eval(0.50) - b.eval(0.50)).abs() +
            (a.eval(0.90) - b.eval(0.90)).abs()) /
        3.0;
  }

  _Parabola _derivePartner(
    _Parabola src, {
    required double topDelta,
    required double botDelta,
  }) {
    final slopeShift = (botDelta - topDelta) / 0.80;
    final cShift = topDelta - slopeShift * 0.12;
    return _Parabola(src.a, src.b + slopeShift, src.c + cShift);
  }

  List<Offset> _sampleCurve(_Parabola p) {
    final pts = <Offset>[];
    for (int i = 0; i <= _curveSteps; i++) {
      final t = i / _curveSteps;
      final ny = _roiTop + (_roiBottom - _roiTop) * t;
      final nx = p.eval(t).clamp(0.02, 0.98);
      pts.add(Offset(nx, ny));
    }
    return pts;
  }

  _Parabola? _fitParabolaIrls(List<_LanePoint> pts) {
    if (pts.length < 4) return null;

    double minT = 1.0;
    double maxT = 0.0;
    for (final p in pts) {
      if (p.t < minT) minT = p.t;
      if (p.t > maxT) maxT = p.t;
    }
    if (maxT - minT < 0.12) return null;

    final weights = List<double>.generate(pts.length, (i) => pts[i].weight);
    _Parabola? current;

    for (int iter = 0; iter < 3; iter++) {
      final useQuadratic = pts.length >= 10 && (maxT - minT) >= 0.30;
      current = useQuadratic
          ? _solveQuadratic(pts, weights)
          : _solveLinear(pts, weights);
      if (current == null) return null;

      const tol = 0.014;
      for (int i = 0; i < pts.length; i++) {
        final err = (pts[i].nx - current.eval(pts[i].t)).abs();
        final huber = err <= tol ? 1.0 : tol / err;
        weights[i] = pts[i].weight * huber;
      }
    }

    if (current == null || current.a.abs() > 1.4) return null;
    return current;
  }

  _Parabola? _solveLinear(List<_LanePoint> pts, List<double> w) {
    double sw = 0, st = 0, sx = 0, stt = 0, stx = 0;
    for (int i = 0; i < pts.length; i++) {
      final wi = w[i];
      final ti = pts[i].t;
      final xi = pts[i].nx;
      sw += wi;
      st += wi * ti;
      sx += wi * xi;
      stt += wi * ti * ti;
      stx += wi * ti * xi;
    }
    final denom = sw * stt - st * st;
    if (denom.abs() < 1e-8) return null;
    final b = (sw * stx - st * sx) / denom;
    final c = (sx - b * st) / sw;
    return _Parabola(0.0, b, c);
  }

  _Parabola? _solveQuadratic(List<_LanePoint> pts, List<double> w) {
    double s0 = 0, s1 = 0, s2 = 0, s3 = 0, s4 = 0;
    double y0 = 0, y1 = 0, y2 = 0;
    for (int i = 0; i < pts.length; i++) {
      final wi = w[i];
      final t1 = pts[i].t;
      final t2 = t1 * t1;
      final xi = pts[i].nx;
      s0 += wi;
      s1 += wi * t1;
      s2 += wi * t2;
      s3 += wi * t2 * t1;
      s4 += wi * t2 * t2;
      y0 += wi * xi;
      y1 += wi * xi * t1;
      y2 += wi * xi * t2;
    }

    final m = [
      [s4, s3, s2, y2],
      [s3, s2, s1, y1],
      [s2, s1, s0, y0],
    ];

    for (int col = 0; col < 3; col++) {
      int pivot = col;
      for (int r = col + 1; r < 3; r++) {
        if (m[r][col].abs() > m[pivot][col].abs()) pivot = r;
      }
      if (m[pivot][col].abs() < 1e-9) return _solveLinear(pts, w);
      final tmp = m[col];
      m[col] = m[pivot];
      m[pivot] = tmp;

      final div = m[col][col];
      for (int k = col; k < 4; k++) {
        m[col][k] /= div;
      }
      for (int r = 0; r < 3; r++) {
        if (r == col) continue;
        final factor = m[r][col];
        for (int k = col; k < 4; k++) {
          m[r][k] -= factor * m[col][k];
        }
      }
    }

    return _Parabola(m[0][3], m[1][3], m[2][3]);
  }

  (int, int) _displayToSensor({
    required double nx,
    required double ny,
    required int width,
    required int height,
    required int sensorOrientation,
  }) {
    late double snx;
    late double sny;
    switch (sensorOrientation) {
      case 90:
        snx = ny;
        sny = 1.0 - nx;
        break;
      case 180:
        snx = 1.0 - nx;
        sny = 1.0 - ny;
        break;
      case 270:
        snx = 1.0 - ny;
        sny = nx;
        break;
      default:
        snx = nx;
        sny = ny;
    }
    final sx = (snx * (width - 1)).round().clamp(0, width - 1);
    final sy = (sny * (height - 1)).round().clamp(0, height - 1);
    return (sx, sy);
  }
}
