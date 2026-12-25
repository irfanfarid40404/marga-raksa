import 'package:flutter_test/flutter_test.dart';
import 'package:margaraksa/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Navigates across all Indonesian screens', (tester) async {
    await tester.pumpWidget(const MargaRaksaApp());
    await tester.pumpAndSettle();

    // Beranda
    expect(find.text('LaneGuard'), findsOneWidget);
    expect(find.text('Mulai Pemantauan'), findsOneWidget);

    // Pantau -> Pantau Langsung
    await tester.tap(find.text('Pantau'));
    await tester.pumpAndSettle();
    expect(find.text('Pantau Langsung'), findsOneWidget);
    expect(find.text('Kondisi Mengemudi Normal'), findsOneWidget);

    // Pindah ke Kabin Pengemudi
    await tester.tap(find.text('Kabin Pengemudi'));
    await tester.pumpAndSettle();
    expect(find.text('Status Kelelahan Pengemudi'), findsOneWidget);

    // Lihat Status Peringatan -> Antarmuka Peringatan
    await tester.tap(find.text('Lihat Status Peringatan'));
    await tester.pumpAndSettle();
    expect(find.text('Antarmuka Peringatan'), findsOneWidget);
    expect(find.text('Keluar Jalur Terdeteksi'), findsOneWidget);
    expect(find.text('Tanda Kelelahan Pengemudi Terdeteksi'), findsOneWidget);

    // Riwayat -> Ringkasan Sesi
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Ringkasan Sesi'), findsOneWidget);
    expect(find.text('Sesi dimulai'), findsOneWidget);

    // Pengaturan
    await tester.tap(find.text('Pengaturan'));
    await tester.pumpAndSettle();
    expect(find.text('Peringatan Keluar Jalur'), findsOneWidget);
    expect(find.text('Tentang LaneGuard'), findsOneWidget);
  });

  testWidgets('Camera monitoring renders cleanly in landscape', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MargaRaksaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pantau'));
    await tester.pumpAndSettle();
    expect(find.text('Pantau Langsung'), findsOneWidget);
    expect(find.text('Kondisi Mengemudi Normal'), findsOneWidget);

    await tester.tap(find.text('Kabin Pengemudi'));
    await tester.pumpAndSettle();
    expect(find.text('Status Kelelahan Pengemudi'), findsOneWidget);
  });
}
