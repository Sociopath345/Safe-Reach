import 'dart:async';

import 'package:flutter/foundation.dart';

import 'sos_service.dart';

enum SosMode { idle, dispatching, active }

enum LogSeverity { info, success, warning, critical }

class OrchestratorLogEntry {
  const OrchestratorLogEntry({
    required this.timestamp,
    required this.message,
    required this.severity,
  });

  final String timestamp;
  final String message;
  final LogSeverity severity;
}

/// Lightweight agentic orchestrator for the SOS lifecycle.
/// Observes connectivity, location availability, SMS dispatch status, and
/// elapsed time without user confirmation, then adapts automatically.
class SosOrchestrator extends ChangeNotifier {
  SosOrchestrator({
    PlatformSosService? sosService,
    this.escalationDelay = const Duration(seconds: 15),
    this.autoFollowUpSmsOnEscalation = true,
  }) : _sosService = sosService ?? createPlatformSosService();

  final PlatformSosService _sosService;
  final Duration escalationDelay;
  final bool autoFollowUpSmsOnEscalation;

  static const int maxSmsLength = 160;
  static const String fallbackLocationLabel = 'Location unavailable — call me';
  static const String _fallbackLocationSmsText =
      'Location unavailable - call me';
  static const String safeFollowUpSms = "I'm safe now.";

  SosMode _mode = SosMode.idle;
  bool _simulateNoData = false;
  bool _useDemoCoords = true;
  String _emergencyPhone = '+65 9123 4567';

  LocationFix? _lastLocation;
  SmsStatus? _lastSmsStatus;
  String _smsPayload = '';
  bool _isEscalated = false;
  bool _followUpSmsSent = false;
  int _activeSeconds = 0;
  int _sessionId = 0;

  final List<OrchestratorLogEntry> _decisionLog = <OrchestratorLogEntry>[];
  Timer? _escalationTimer;
  Timer? _tickerTimer;

  PlatformSosService get sosService => _sosService;
  SosMode get mode => _mode;
  bool get isIdle => _mode == SosMode.idle;
  bool get isDispatching => _mode == SosMode.dispatching;
  bool get isActive => _mode == SosMode.active;

  bool get simulateNoData => _simulateNoData;
  bool get useDemoCoords => _useDemoCoords;
  String get emergencyPhone => _emergencyPhone;

  LocationFix? get lastLocation => _lastLocation;
  SmsStatus? get lastSmsStatus => _lastSmsStatus;
  String get smsPayload => _smsPayload;
  bool get isEscalated => _isEscalated;
  bool get followUpSmsSent => _followUpSmsSent;
  int get activeSeconds => _activeSeconds;

  List<OrchestratorLogEntry> get decisionLog =>
      List<OrchestratorLogEntry>.unmodifiable(_decisionLog);

  Future<void> initializePermissions() => _sosService.requestPermissions();

  void setSimulateNoData(bool value) {
    if (_simulateNoData == value) return;
    _simulateNoData = value;
    notifyListeners();
  }

  void setUseDemoCoords(bool value) {
    if (_useDemoCoords == value) return;
    _useDemoCoords = value;
    notifyListeners();
  }

  void setEmergencyPhone(String phone) {
    final trimmed = phone.trim();
    if (trimmed.isEmpty || trimmed == _emergencyPhone) return;
    _emergencyPhone = trimmed;
    notifyListeners();
  }

  /// Builds a GSM-7 safe SMS payload guaranteed to stay under 160 characters.
  static String buildSmsPayload(LocationFix? fix) {
    final locationPart = fix != null ? fix.mapsUrl : _fallbackLocationSmsText;
    final candidate = 'SOS! Need help. $locationPart';
    if (candidate.length <= maxSmsLength) {
      return candidate;
    }
    return candidate.substring(0, maxSmsLength);
  }

  Future<void> triggerSos() async {
    if (_mode == SosMode.dispatching) return;

    _stopTimers();
    final currentSession = ++_sessionId;

    _mode = SosMode.dispatching;
    _lastLocation = null;
    _lastSmsStatus = null;
    _smsPayload = '';
    _isEscalated = false;
    _followUpSmsSent = false;
    _activeSeconds = 0;
    _decisionLog.clear();

    final networkState = _simulateNoData ? 'SMS ONLY' : 'ONLINE';
    _appendLog(
      '00:00',
      'Context: $networkState. Assessing GPS (${_useDemoCoords ? 'demo coords' : 'hardware + fallback'})...',
      LogSeverity.info,
    );
    notifyListeners();

    final fix = await _sosService.getLocationWithFallback(
      useDemoCoords: _useDemoCoords,
    );
    if (currentSession != _sessionId) return;

    _lastLocation = fix;
    _smsPayload = buildSmsPayload(fix);

    if (fix != null) {
      _replaceOrAppendAssessment(
        '00:00',
        '$networkState + ${fix.sourceLabel} -> selected Maps link payload (${_smsPayload.length}/160).',
        LogSeverity.info,
      );
    } else {
      _replaceOrAppendAssessment(
        '00:00',
        '$networkState + GPS unavailable -> "$fallbackLocationLabel" payload.',
        LogSeverity.warning,
      );
    }
    notifyListeners();

    final smsStatus = await _sosService.sendSms(
      phone: _emergencyPhone,
      message: _smsPayload,
    );
    if (currentSession != _sessionId) return;

    _lastSmsStatus = smsStatus;
    _mode = SosMode.active;

    if (smsStatus.isSuccess) {
      final modeSuffix = _simulateNoData ? ' over cellular SMS' : '';
      _appendLog(
        '00:01',
        'SMS SENT$modeSuffix to $_emergencyPhone. Surfacing CALL NOW.',
        LogSeverity.success,
      );
    } else {
      _appendLog(
        '00:01',
        'SMS FAILED (${smsStatus.wireCode}) -> fallback to immediate CALL NOW.',
        LogSeverity.critical,
      );
    }

    _startActiveTimers(currentSession);
    notifyListeners();
  }

  Future<CallDispatchResult> callEmergency() async {
    final result = await _sosService.callEmergency(_emergencyPhone);
    if (_mode == SosMode.active) {
      _appendLog(
        _formatElapsed(_activeSeconds),
        'Voice call triggered via ${result.label} to $_emergencyPhone.',
        result == CallDispatchResult.error
            ? LogSeverity.critical
            : LogSeverity.info,
      );
      notifyListeners();
    }
    return result;
  }

  Future<SmsStatus> cancelWithImSafe() async {
    _sessionId++;
    _stopTimers();

    final status = await _sosService.sendSms(
      phone: _emergencyPhone,
      message: safeFollowUpSms,
    );

    _mode = SosMode.idle;
    _lastLocation = null;
    _lastSmsStatus = null;
    _smsPayload = '';
    _isEscalated = false;
    _followUpSmsSent = false;
    _activeSeconds = 0;
    _decisionLog.clear();
    notifyListeners();

    return status;
  }

  void _startActiveTimers(int session) {
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (session != _sessionId || _mode != SosMode.active) return;
      _activeSeconds++;
      notifyListeners();
    });

    _escalationTimer = Timer(escalationDelay, () async {
      if (session != _sessionId || _mode != SosMode.active) return;
      _isEscalated = true;
      final stamp = _formatElapsed(escalationDelay.inSeconds);
      _appendLog(
        stamp,
        "No 'I'm Safe' after ${escalationDelay.inSeconds}s -> ESCALATED. Highlighting CALL NOW.",
        LogSeverity.critical,
      );
      notifyListeners();

      if (autoFollowUpSmsOnEscalation && _lastSmsStatus == SmsStatus.sent) {
        final followUp = await _sosService.sendSms(
          phone: _emergencyPhone,
          message: 'SOS ESCALATION: Still need help. Please call me now.',
        );
        if (session != _sessionId || _mode != SosMode.active) return;
        if (followUp.isSuccess) {
          _followUpSmsSent = true;
          _appendLog(
            _formatElapsed(_activeSeconds < escalationDelay.inSeconds
                ? escalationDelay.inSeconds
                : _activeSeconds),
            'Follow-up escalation SMS dispatched to $_emergencyPhone.',
            LogSeverity.warning,
          );
          notifyListeners();
        }
      }
    });
  }

  void _replaceOrAppendAssessment(
    String timestamp,
    String message,
    LogSeverity severity,
  ) {
    final entry = OrchestratorLogEntry(
      timestamp: timestamp,
      message: message,
      severity: severity,
    );
    if (_decisionLog.isNotEmpty) {
      _decisionLog[0] = entry;
    } else {
      _decisionLog.add(entry);
    }
  }

  void _appendLog(String timestamp, String message, LogSeverity severity) {
    _decisionLog.add(
      OrchestratorLogEntry(
        timestamp: timestamp,
        message: message,
        severity: severity,
      ),
    );
    // Keep the live feed compact (4 entries max) for a clean single-screen HUD.
    if (_decisionLog.length > 4) {
      _decisionLog.removeAt(0);
    }
  }

  String _formatElapsed(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _stopTimers() {
    _escalationTimer?.cancel();
    _escalationTimer = null;
    _tickerTimer?.cancel();
    _tickerTimer = null;
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }
}
