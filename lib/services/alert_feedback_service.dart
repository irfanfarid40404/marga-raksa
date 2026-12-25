import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'app_settings.dart';

/// Mengelola efek suara dan getaran saat terjadi peringatan keselamatan.
class AlertFeedbackService {
  static const MethodChannel _systemChannel = MethodChannel('margaraksa/system');

  static DateTime _lastLaneAlert = DateTime.fromMillisecondsSinceEpoch(0);
  static DateTime _lastVehicleAlert = DateTime.fromMillisecondsSinceEpoch(0);
  static DateTime _lastFatigueAlert = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> triggerLaneAlert(AppSettings settings) async {
    if (!settings.laneDepartureAlert) return;
    final now = DateTime.now();
    if (now.difference(_lastLaneAlert) < settings.alertCooldown) return;
    _lastLaneAlert = now;
    await _dispatch(settings, type: 'lane', vibrateMs: 260);
  }

  static Future<void> triggerVehicleAlert(AppSettings settings) async {
    if (!settings.laneDepartureAlert) return;
    final now = DateTime.now();
    if (now.difference(_lastVehicleAlert) < settings.alertCooldown) return;
    _lastVehicleAlert = now;
    await _dispatch(settings, type: 'vehicle', vibrateMs: 320);
  }

  static Future<void> triggerFatigueAlert(AppSettings settings) async {
    if (!settings.fatigueAlert) return;
    final now = DateTime.now();
    if (now.difference(_lastFatigueAlert) < settings.alertCooldown) return;
    _lastFatigueAlert = now;
    await _dispatch(settings, type: 'fatigue', vibrateMs: 450);
  }

  static Future<void> _dispatch(
    AppSettings settings, {
    required String type,
    required int vibrateMs,
  }) async {
    if (settings.audioWarning) {
      if (!kIsWeb && Platform.isAndroid) {
        try {
          await _systemChannel.invokeMethod('playAlertTone', {'type': type});
        } catch (_) {}
      } else {
        await SystemSound.play(SystemSoundType.alert);
      }
    }

    if (settings.vibrationAlerts) {
      if (!kIsWeb && Platform.isAndroid) {
        try {
          await _systemChannel.invokeMethod('vibrate', {
            'durationMs': vibrateMs,
          });
        } catch (_) {
          await HapticFeedback.heavyImpact();
        }
      } else {
        await HapticFeedback.heavyImpact();
      }
    }
  }
}
