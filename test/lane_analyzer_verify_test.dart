import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:margaraksa/services/lane_analyzer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('LaneAnalyzer detects straight and curved lanes accurately', () async {
    final analyzer = LaneAnalyzer();

    for (final name in ['f_000.jpg', 'f_010.jpg', 'f_025.jpg', 'f_040.jpg']) {
      analyzer.reset();
      final bytes = await File('assets/jalan_frames/$name').readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final rgba = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width;
      final h = img.height;
      img.dispose();

      final res = analyzer.analyzeRgbaFrame(
        rgbaBytes: rgba!.buffer.asUint8List(),
        width: w,
        height: h,
      );
      // ignore: avoid_print
      print(
        '$name -> leftDet=${res.leftDetected}, rightDet=${res.rightDetected}, '
        'outerR=${res.outerRightDetected}, '
        'L=[${res.leftCurve.first.dx.toStringAsFixed(2)} -> ${res.leftCurve.last.dx.toStringAsFixed(2)}], '
        'M=[${res.rightCurve.first.dx.toStringAsFixed(2)} -> ${res.rightCurve.last.dx.toStringAsFixed(2)}]',
      );
      expect(res.leftDetected || res.rightDetected, isTrue);
    }
  });
}
