import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'app_settings.dart';

enum SessionEventType { started, laneWarning, fatigueWarning, stopped }

class SessionEvent {
  const SessionEvent({
    required this.type,
    required this.label,
    required this.timestamp,
  });

  final SessionEventType type;
  final String label;
  final DateTime timestamp;

  String get formattedTime {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'label': label,
    'timestamp': timestamp.toIso8601String(),
  };

  factory SessionEvent.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? 'started';
    final parsedType = SessionEventType.values.firstWhere(
      (e) => e.name == typeName,
      orElse: () => SessionEventType.started,
    );
    return SessionEvent(
      type: parsedType,
      label: json['label'] as String? ?? '',
      timestamp:
          DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.startTime,
    required this.endTime,
    required this.elapsedSeconds,
    required this.laneWarnings,
    required this.fatigueWarnings,
    required this.events,
  });

  final String id;
  final DateTime startTime;
  final DateTime endTime;
  final int elapsedSeconds;
  final int laneWarnings;
  final int fatigueWarnings;
  final List<SessionEvent> events;

  Duration get elapsed => Duration(seconds: elapsedSeconds);

  String get formattedDate {
    final now = DateTime.now();
    final isToday =
        startTime.year == now.year &&
        startTime.month == now.month &&
        startTime.day == now.day;
    final sH = startTime.hour.toString().padLeft(2, '0');
    final sM = startTime.minute.toString().padLeft(2, '0');
    final eH = endTime.hour.toString().padLeft(2, '0');
    final eM = endTime.minute.toString().padLeft(2, '0');
    if (isToday) return 'Hari Ini • $sH:$sM – $eH:$eM';
    final d = startTime.day.toString().padLeft(2, '0');
    final mo = startTime.month.toString().padLeft(2, '0');
    return '$d/$mo/${startTime.year} • $sH:$sM – $eH:$eM';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime.toIso8601String(),
    'elapsedSeconds': elapsedSeconds,
    'laneWarnings': laneWarnings,
    'fatigueWarnings': fatigueWarnings,
    'events': events.map((e) => e.toJson()).toList(),
  };

  factory SessionRecord.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'] as List<dynamic>? ?? const [];
    return SessionRecord(
      id: json['id'] as String? ?? '',
      startTime:
          DateTime.tryParse(json['startTime'] as String? ?? '') ??
          DateTime.now(),
      endTime:
          DateTime.tryParse(json['endTime'] as String? ?? '') ??
          DateTime.now(),
      elapsedSeconds: json['elapsedSeconds'] as int? ?? 0,
      laneWarnings: json['laneWarnings'] as int? ?? 0,
      fatigueWarnings: json['fatigueWarnings'] as int? ?? 0,
      events: rawEvents
          .whereType<Map<String, dynamic>>()
          .map(SessionEvent.fromJson)
          .toList(),
    );
  }
}

class SessionManager extends ChangeNotifier {
  bool _isRunning = false;
  bool _isPaused = false;
  DateTime? _startTime;
  DateTime? _endTime;
  Duration _elapsed = Duration.zero;
  int _laneWarnings = 0;
  int _fatigueWarnings = 0;
  final List<SessionEvent> _events = [];
  final List<SessionRecord> _history = [];

  Timer? _timer;
  DateTime _lastLaneWarnAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastFatigueWarnAt = DateTime.fromMillisecondsSinceEpoch(0);

  bool get isRunning => _isRunning;
  bool get isPaused => _isPaused;
  bool get hasSession => _startTime != null;
  Duration get elapsed => _elapsed;
  int get laneWarnings => _laneWarnings;
  int get fatigueWarnings => _fatigueWarnings;
  List<SessionEvent> get events => List.unmodifiable(_events);
  List<SessionRecord> get history => List.unmodifiable(_history);

  String get formattedElapsed => formatDuration(_elapsed);

  String get formattedTimeRange {
    if (_startTime == null) return 'Belum ada sesi';
    final now = DateTime.now();
    final isToday =
        _startTime!.year == now.year &&
        _startTime!.month == now.month &&
        _startTime!.day == now.day;
    final sH = _startTime!.hour.toString().padLeft(2, '0');
    final sM = _startTime!.minute.toString().padLeft(2, '0');
    final end = _endTime ?? DateTime.now();
    final eH = end.hour.toString().padLeft(2, '0');
    final eM = end.minute.toString().padLeft(2, '0');
    if (isToday) return 'Hari Ini • $sH:$sM – $eH:$eM';
    final d = _startTime!.day.toString().padLeft(2, '0');
    final mo = _startTime!.month.toString().padLeft(2, '0');
    return '$d/$mo/${_startTime!.year} • $sH:$sM – $eH:$eM';
  }

  String get shortSummaryTitle {
    if (_startTime == null) return 'Belum ada sesi terekam';
    final mins = _elapsed.inMinutes;
    final secs = _elapsed.inSeconds % 60;
    return '${mins}m ${secs}d • Sesi Pemantauan';
  }

  String get shortSummarySubtitle {
    if (_startTime == null) return 'Tekan Mulai Pemantauan untuk merekam';
    return '$_laneWarnings peringatan jalur • $_fatigueWarnings peringatan lelah';
  }

  void startSession() {
    _timer?.cancel();
    final now = DateTime.now();
    _isRunning = true;
    _isPaused = false;
    _startTime = now;
    _endTime = null;
    _elapsed = Duration.zero;
    _laneWarnings = 0;
    _fatigueWarnings = 0;
    _events
      ..clear()
      ..add(
        SessionEvent(
          type: SessionEventType.started,
          label: 'Sesi dimulai',
          timestamp: now,
        ),
      );
    _startTicker();
    notifyListeners();
  }

  void togglePause() {
    if (!_isRunning) return;
    _isPaused = !_isPaused;
    notifyListeners();
  }

  void stopSession() {
    _timer?.cancel();
    _timer = null;
    if (!_isRunning && _startTime == null) return;
    final now = DateTime.now();
    _isRunning = false;
    _isPaused = false;
    _endTime = now;
    if (_events.isEmpty || _events.last.type != SessionEventType.stopped) {
      _events.add(
        SessionEvent(
          type: SessionEventType.stopped,
          label: 'Sesi dihentikan',
          timestamp: now,
        ),
      );
    }
    if (_startTime != null) {
      final record = SessionRecord(
        id: now.millisecondsSinceEpoch.toString(),
        startTime: _startTime!,
        endTime: now,
        elapsedSeconds: _elapsed.inSeconds,
        laneWarnings: _laneWarnings,
        fatigueWarnings: _fatigueWarnings,
        events: List<SessionEvent>.from(_events),
      );
      _history.insert(0, record);
      if (_history.length > 50) {
        _history.removeRange(50, _history.length);
      }
      _saveHistory();
    }
    notifyListeners();
  }

  Future<void> loadHistory() async {
    if (kIsWeb) return;
    try {
      final dir = await AppSettings.resolveStorageDir();
      final file = File('$dir/margaraksa_history.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
      _history
        ..clear()
        ..addAll(
          decoded.whereType<Map<String, dynamic>>().map(SessionRecord.fromJson),
        );
      if (_startTime == null && _history.isNotEmpty) {
        _applyRecordToSummary(_history.first);
      }
      notifyListeners();
    } catch (_) {}
  }

  void selectHistoryRecord(SessionRecord record) {
    if (_isRunning) return;
    _applyRecordToSummary(record);
    notifyListeners();
  }

  void _applyRecordToSummary(SessionRecord record) {
    _startTime = record.startTime;
    _endTime = record.endTime;
    _elapsed = record.elapsed;
    _laneWarnings = record.laneWarnings;
    _fatigueWarnings = record.fatigueWarnings;
    _events
      ..clear()
      ..addAll(record.events);
  }

  Future<void> clearHistory() async {
    _history.clear();
    if (!_isRunning) {
      _startTime = null;
      _endTime = null;
      _elapsed = Duration.zero;
      _laneWarnings = 0;
      _fatigueWarnings = 0;
      _events.clear();
    }
    notifyListeners();
    if (kIsWeb) return;
    try {
      final dir = await AppSettings.resolveStorageDir();
      final file = File('$dir/margaraksa_history.json');
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    if (kIsWeb) return;
    try {
      final dir = await AppSettings.resolveStorageDir();
      final file = File('$dir/margaraksa_history.json');
      await file.writeAsString(
        jsonEncode(_history.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  void recordLaneWarning(String direction) {
    if (!_isRunning || _isPaused) return;
    final now = DateTime.now();
    if (now.difference(_lastLaneWarnAt).inSeconds < 4) return;
    _lastLaneWarnAt = now;
    _laneWarnings++;
    _events.add(
      SessionEvent(
        type: SessionEventType.laneWarning,
        label: 'Keluar jalur ($direction)',
        timestamp: now,
      ),
    );
    notifyListeners();
  }

  void recordFatigueWarning(String reason) {
    if (!_isRunning || _isPaused) return;
    final now = DateTime.now();
    if (now.difference(_lastFatigueWarnAt).inSeconds < 4) return;
    _lastFatigueWarnAt = now;
    _fatigueWarnings++;
    _events.add(
      SessionEvent(
        type: SessionEventType.fatigueWarning,
        label: 'Kelelahan ($reason)',
        timestamp: now,
      ),
    );
    notifyListeners();
  }

  void _startTicker() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isRunning && !_isPaused) {
        _elapsed += const Duration(seconds: 1);
        notifyListeners();
      }
    });
  }

  static String formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
