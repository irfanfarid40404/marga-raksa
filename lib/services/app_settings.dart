import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Menyimpan dan memuat preferensi pengaturan aplikasi secara lokal di perangkat.
class AppSettings extends ChangeNotifier {
  static const MethodChannel _systemChannel = MethodChannel('margaraksa/system');
  static String? _cachedDir;

  bool _laneDepartureAlert = true;
  bool _fatigueAlert = true;
  bool _audioWarning = true;
  bool _vibrationAlerts = false;
  String _sensitivity = 'Standar';

  bool get laneDepartureAlert => _laneDepartureAlert;
  bool get fatigueAlert => _fatigueAlert;
  bool get audioWarning => _audioWarning;
  bool get vibrationAlerts => _vibrationAlerts;
  String get sensitivity => _sensitivity;

  /// Jeda minimum antar efek suara/getar sesuai tingkat sensitivitas.
  Duration get alertCooldown {
    switch (_sensitivity) {
      case 'Tinggi':
        return const Duration(milliseconds: 1500);
      case 'Rendah':
        return const Duration(milliseconds: 4000);
      default:
        return const Duration(milliseconds: 2500);
    }
  }

  /// Resolusi direktori penyimpanan lokal aplikasi di HP.
  static Future<String> resolveStorageDir() async {
    if (_cachedDir != null) return _cachedDir!;
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final dir = await _systemChannel.invokeMethod<String>('getFilesDir');
        if (dir != null && dir.isNotEmpty) {
          _cachedDir = dir;
          return dir;
        }
      } catch (_) {}
    }
    _cachedDir = Directory.systemTemp.path;
    return _cachedDir!;
  }

  Future<void> load() async {
    if (kIsWeb) return;
    try {
      final dir = await resolveStorageDir();
      final file = File('$dir/margaraksa_settings.json');
      if (!await file.exists()) return;
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _laneDepartureAlert = data['laneDepartureAlert'] as bool? ?? true;
      _fatigueAlert = data['fatigueAlert'] as bool? ?? true;
      _audioWarning = data['audioWarning'] as bool? ?? true;
      _vibrationAlerts = data['vibrationAlerts'] as bool? ?? false;
      final sens = data['sensitivity'] as String? ?? 'Standar';
      if (sens == 'Rendah' || sens == 'Standar' || sens == 'Tinggi') {
        _sensitivity = sens;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    if (kIsWeb) return;
    try {
      final dir = await resolveStorageDir();
      final file = File('$dir/margaraksa_settings.json');
      await file.writeAsString(
        jsonEncode({
          'laneDepartureAlert': _laneDepartureAlert,
          'fatigueAlert': _fatigueAlert,
          'audioWarning': _audioWarning,
          'vibrationAlerts': _vibrationAlerts,
          'sensitivity': _sensitivity,
        }),
      );
    } catch (_) {}
  }

  void setLaneDepartureAlert(bool value) {
    if (_laneDepartureAlert == value) return;
    _laneDepartureAlert = value;
    notifyListeners();
    _save();
  }

  void setFatigueAlert(bool value) {
    if (_fatigueAlert == value) return;
    _fatigueAlert = value;
    notifyListeners();
    _save();
  }

  void setAudioWarning(bool value) {
    if (_audioWarning == value) return;
    _audioWarning = value;
    notifyListeners();
    _save();
  }

  void setVibrationAlerts(bool value) {
    if (_vibrationAlerts == value) return;
    _vibrationAlerts = value;
    notifyListeners();
    _save();
  }

  void setSensitivity(String value) {
    if (_sensitivity == value) return;
    _sensitivity = value;
    notifyListeners();
    _save();
  }

  Future<bool> checkCameraPermission() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final granted = await _systemChannel.invokeMethod<bool>(
        'checkCameraPermission',
      );
      return granted ?? true;
    } catch (_) {
      return true;
    }
  }
}
