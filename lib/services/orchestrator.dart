import 'dart:async';

import 'package:flutter/foundation.dart';

import 'evidence_vault_service.dart';
import 'sos_service.dart';

enum SosMode { idle, dispatching, active }

enum LogSeverity { info, success, warning, critical }

enum SosIncidentStatus { active, resolved }

class SosIncident {
  const SosIncident({
    required this.id,
    required this.createdAt,
    required this.status,
    required this.locationLabel,
    required this.contactPhone,
    required this.smsOnly,
    this.escalated = false,
    this.durationSeconds = 0,
  });

  final String id;
  final DateTime createdAt;
  final SosIncidentStatus status;
  final String locationLabel;
  final String contactPhone;
  final bool smsOnly;
  final bool escalated;
  final int durationSeconds;

  SosIncident copyWith({
    SosIncidentStatus? status,
    bool? escalated,
    int? durationSeconds,
  }) {
    return SosIncident(
      id: id,
      createdAt: createdAt,
      status: status ?? this.status,
      locationLabel: locationLabel,
      contactPhone: contactPhone,
      smsOnly: smsOnly,
      escalated: escalated ?? this.escalated,
      durationSeconds: durationSeconds ?? this.durationSeconds,
    );
  }
}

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

/// Closed-loop lightweight agentic orchestrator for the SOS lifecycle.
/// Observes connectivity, GPS + offline landmark, battery %, real carrier
/// SMS receipt, and elapsed time — automatically cascading to a backup
/// emergency contact when needed.
class SosOrchestrator extends ChangeNotifier {
  SosOrchestrator({
    PlatformSosService? sosService,
    EvidenceVaultService? evidenceVaultService,
    this.escalationDelay = const Duration(seconds: 15),
    this.evidenceSnapshotInterval = const Duration(seconds: 10),
    this.autoFollowUpSmsOnEscalation = true,
  })  : _sosService = sosService ?? createPlatformSosService(),
        _evidenceVault = evidenceVaultService ?? createEvidenceVaultService();

  final PlatformSosService _sosService;
  final EvidenceVaultService _evidenceVault;
  final Duration escalationDelay;
  final Duration evidenceSnapshotInterval;
  final bool autoFollowUpSmsOnEscalation;

  static const int maxSmsLength = 160;
  static const String fallbackLocationLabel = 'Location unavailable — call me';
  static const String _fallbackLocationSmsText =
      'Location unavailable - call me';
  static const String safeFollowUpSms = "I'm safe now.";

  SosMode _mode = SosMode.idle;
  bool _simulateNoData = false;
  // Real GPS must be the safe default. Demo coordinates are opt-in from the
  // Demo Controls sheet so an SOS can never silently report Singapore.
  bool _useDemoCoords = false;
  bool _simulatePrimaryFailure = false;
  bool _simulateRouteDeviation = false;
  bool _isMyanmar = false;
  bool _isStealthMode = false;

  String _emergencyPhone = '+65 9123 4567';
  String _backupPhone = '+95 9 4210 8899';
  String _emergencyContactName = 'Trusted contact';
  String _backupContactName = 'Backup contact';

  LocationFix? _lastLocation;
  String? _nearestLandmark;
  int? _batteryLevel;
  SmsStatus? _lastSmsStatus;
  String _smsPayload = '';
  bool _isEscalated = false;
  bool _followUpSmsSent = false;
  bool _backupContactAlerted = false;
  int _activeSeconds = 0;
  int _sessionId = 0;

  // Reach-Safe Dead Man's Switch Timer
  Duration? _reachSafeRemaining;
  Timer? _reachSafeTimer;

  // Auto-Evidence Vault
  final List<EvidenceClip> _vaultClips = <EvidenceClip>[];
  bool _isCapturingEvidence = false;
  int _snapshotCounter = 0;
  Timer? _snapshotTimer;
  bool _disposed = false;

  final List<OrchestratorLogEntry> _decisionLog = <OrchestratorLogEntry>[];
  final List<SosIncident> _incidentHistory = <SosIncident>[];
  Timer? _escalationTimer;
  Timer? _tickerTimer;

  PlatformSosService get sosService => _sosService;
  SosMode get mode => _mode;
  bool get isIdle => _mode == SosMode.idle;
  bool get isDispatching => _mode == SosMode.dispatching;
  bool get isActive => _mode == SosMode.active;

  bool get simulateNoData => _simulateNoData;
  bool get useDemoCoords => _useDemoCoords;
  bool get simulatePrimaryFailure => _simulatePrimaryFailure;
  bool get simulateRouteDeviation => _simulateRouteDeviation;
  bool get isMyanmar => _isMyanmar;
  bool get isStealthMode => _isStealthMode;

  bool get isReachSafeActive => _reachSafeRemaining != null;
  Duration? get reachSafeRemaining => _reachSafeRemaining;

  List<EvidenceClip> get vaultClips =>
      List<EvidenceClip>.unmodifiable(_vaultClips);
  bool get isCapturingEvidence => _isCapturingEvidence;
  EvidenceSyncState get vaultOverallSyncState {
    if (_vaultClips.isEmpty) {
      return _simulateNoData
          ? EvidenceSyncState.queuedOffline
          : EvidenceSyncState.synced;
    }
    final hasQueued = _vaultClips
        .any((c) => c.syncState == EvidenceSyncState.queuedOffline);
    return hasQueued
        ? EvidenceSyncState.queuedOffline
        : EvidenceSyncState.synced;
  }

  String get emergencyPhone => _emergencyPhone;
  String get backupPhone => _backupPhone;
  String get emergencyContactName => _emergencyContactName;
  String get backupContactName => _backupContactName;

  LocationFix? get lastLocation => _lastLocation;
  String? get nearestLandmark => _nearestLandmark;
  int? get batteryLevel => _batteryLevel;
  SmsStatus? get lastSmsStatus => _lastSmsStatus;
  String get smsPayload => _smsPayload;
  bool get isEscalated => _isEscalated;
  bool get followUpSmsSent => _followUpSmsSent;
  bool get backupContactAlerted => _backupContactAlerted;
  int get activeSeconds => _activeSeconds;

  List<OrchestratorLogEntry> get decisionLog =>
      List<OrchestratorLogEntry>.unmodifiable(_decisionLog);

  List<SosIncident> get incidentHistory =>
      List<SosIncident>.unmodifiable(_incidentHistory);

  Future<void> initializePermissions() => _sosService.requestPermissions();

  void setSimulateNoData(bool value) {
    if (_simulateNoData == value) return;
    _simulateNoData = value;
    notifyListeners();
    if (!value) {
      _syncPendingVaultClips();
    }
  }

  void setUseDemoCoords(bool value) {
    if (_useDemoCoords == value) return;
    _useDemoCoords = value;
    notifyListeners();
  }

  void setSimulatePrimaryFailure(bool value) {
    if (_simulatePrimaryFailure == value) return;
    _simulatePrimaryFailure = value;
    notifyListeners();
  }

  void setSimulateRouteDeviation(bool value) {
    if (_simulateRouteDeviation == value) return;
    _simulateRouteDeviation = value;
    notifyListeners();
    if (value && _mode == SosMode.idle) {
      triggerSos(triggerReason: 'Route deviation detected');
    }
  }

  void startReachSafeTimer(Duration duration) {
    _reachSafeTimer?.cancel();
    _reachSafeRemaining = duration;
    notifyListeners();

    _reachSafeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = _reachSafeRemaining;
      if (remaining == null) {
        _reachSafeTimer?.cancel();
        return;
      }
      final next = remaining - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        _reachSafeTimer?.cancel();
        _reachSafeRemaining = null;
        notifyListeners();
        if (_mode == SosMode.idle) {
          triggerSos(triggerReason: 'Reach-Safe timer expired (00:00)');
        }
      } else {
        _reachSafeRemaining = next;
        notifyListeners();
      }
    });
  }

  void extendReachSafeTimer(Duration extra) {
    if (_reachSafeRemaining == null) return;
    _reachSafeRemaining = _reachSafeRemaining! + extra;
    notifyListeners();
  }

  void stopReachSafeTimer() {
    _reachSafeTimer?.cancel();
    _reachSafeTimer = null;
    if (_reachSafeRemaining != null || _simulateRouteDeviation) {
      _reachSafeRemaining = null;
      _simulateRouteDeviation = false;
      notifyListeners();
    }
  }

  void toggleLanguage() {
    _isMyanmar = !_isMyanmar;
    notifyListeners();
  }

  void setStealthMode(bool value) {
    if (_isStealthMode == value) return;
    _isStealthMode = value;
    notifyListeners();
  }

  void setEmergencyPhone(String phone) {
    final trimmed = phone.trim();
    if (trimmed.isEmpty || trimmed == _emergencyPhone) return;
    _emergencyPhone = trimmed;
    notifyListeners();
  }

  void setBackupPhone(String phone) {
    final trimmed = phone.trim();
    if (trimmed == _backupPhone) return;
    _backupPhone = trimmed;
    notifyListeners();
  }

  void setEmergencyContactName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == _emergencyContactName) return;
    _emergencyContactName = trimmed;
    notifyListeners();
  }

  void setBackupContactName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == _backupContactName) return;
    _backupContactName = trimmed;
    notifyListeners();
  }

  /// Builds a GSM-7 safe SMS payload guaranteed to stay under 160 characters,
  /// enriched with offline nearest landmark and battery % when available.
  static String buildSmsPayload(
    LocationFix? fix, {
    int? batteryLevel,
    String? landmark,
  }) {
    final batPart = batteryLevel != null ? ' Bat:$batteryLevel%' : '';
    final String candidate;
    if (fix != null) {
      final nearPart =
          (landmark != null && landmark.isNotEmpty) ? ' Near $landmark.' : '';
      candidate = 'SOS!$nearPart$batPart ${fix.mapsUrl}';
    } else {
      candidate = 'SOS! Need help.$batPart $_fallbackLocationSmsText';
    }

    if (candidate.length <= maxSmsLength) {
      return candidate;
    }
    return candidate.substring(0, maxSmsLength);
  }

  Future<void> triggerSos({String? triggerReason}) async {
    if (_mode == SosMode.dispatching) return;

    _stopTimers();
    _reachSafeTimer?.cancel();
    _reachSafeTimer = null;
    _reachSafeRemaining = null;
    final currentSession = ++_sessionId;

    _mode = SosMode.dispatching;
    _lastLocation = null;
    _nearestLandmark = null;
    _batteryLevel = null;
    _lastSmsStatus = null;
    _smsPayload = '';
    _isEscalated = false;
    _followUpSmsSent = false;
    _backupContactAlerted = false;
    _isStealthMode = false;
    _activeSeconds = 0;
    _decisionLog.clear();
    final incident = SosIncident(
      id: 'SOS-${currentSession.toString().padLeft(3, '0')}',
      createdAt: DateTime.now(),
      status: SosIncidentStatus.active,
      locationLabel: fallbackLocationLabel,
      contactPhone: _emergencyPhone,
      smsOnly: _simulateNoData,
    );
    _incidentHistory.insert(0, incident);
    if (_incidentHistory.length > 12) _incidentHistory.removeLast();

    final networkState = _simulateNoData ? 'SMS ONLY' : 'ONLINE';
    final reasonPrefix =
        triggerReason != null ? '$triggerReason -> ' : 'Context: $networkState. ';
    _appendLog(
      '00:00',
      '${reasonPrefix}Reading GPS, offline landmark & battery...',
      triggerReason != null ? LogSeverity.warning : LogSeverity.info,
    );
    notifyListeners();

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      _sosService.getLocationWithFallback(
        // Offline/demo mode still needs a deterministic coordinate so the
        // SOS preview can include its nearest bundled landmark.
        useDemoCoords: _useDemoCoords || _simulateNoData,
      ),
      _sosService.getBatteryLevel(),
    ]);
    if (currentSession != _sessionId) return;

    final fix = results[0] as LocationFix?;
    final battery = results[1] as int?;
    final landmark = fix != null
        ? OfflineLandmarkResolver.resolveNearest(fix.latitude, fix.longitude)
        : null;

    _lastLocation = fix;
    _batteryLevel = battery;
    _nearestLandmark = landmark;
    _smsPayload = buildSmsPayload(
      fix,
      batteryLevel: battery,
      landmark: landmark,
    );
    _incidentHistory[0] = SosIncident(
      id: incident.id,
      createdAt: incident.createdAt,
      status: SosIncidentStatus.active,
      locationLabel: landmark ?? fix?.sourceLabel ?? fallbackLocationLabel,
      contactPhone: _emergencyPhone,
      smsOnly: _simulateNoData,
    );

    final batTag = battery != null ? ' • Bat:$battery%' : '';
    final triggerTag = triggerReason != null ? '$triggerReason -> ' : '';
    if (fix != null) {
      final lmTag = landmark != null ? ' ($landmark)' : '';
      _replaceOrAppendAssessment(
        '00:00',
        '$triggerTag$networkState + ${fix.sourceLabel}$lmTag$batTag -> ${_smsPayload.length}/160 GSM-7.',
        triggerReason != null ? LogSeverity.warning : LogSeverity.info,
      );
    } else {
      _replaceOrAppendAssessment(
        '00:00',
        '$triggerTag$networkState + No GPS$batTag -> "$fallbackLocationLabel".',
        LogSeverity.warning,
      );
    }
    notifyListeners();

    // Primary Contact #1 dispatch with carrier receipt verification
    SmsStatus primaryStatus = _simulatePrimaryFailure
        ? SmsStatus.error
        : await _sosService.sendSms(
            phone: _emergencyPhone,
            message: _smsPayload,
          );
    if (currentSession != _sessionId) return;

    _lastSmsStatus = primaryStatus;
    _mode = SosMode.active;

    if (primaryStatus.isSuccess) {
      final modeSuffix = _simulateNoData ? ' (cellular SMS)' : '';
      _appendLog(
        '00:01',
        'Carrier confirmed SMS SENT$modeSuffix to #1 ($_emergencyPhone).',
        LogSeverity.success,
      );
    } else if (_backupPhone.isNotEmpty && _backupPhone != _emergencyPhone) {
      _appendLog(
        '00:01',
        'Primary #1 failed (${primaryStatus.wireCode}) -> cascading to Backup #2...',
        LogSeverity.warning,
      );
      notifyListeners();

      final backupStatus = await _sosService.sendSms(
        phone: _backupPhone,
        message: _smsPayload,
      );
      if (currentSession != _sessionId) return;

      if (backupStatus.isSuccess) {
        _backupContactAlerted = true;
        _lastSmsStatus = SmsStatus.sent;
        _appendLog(
          '00:02',
          'Failover succeeded: SMS SENT to Backup #2 ($_backupPhone).',
          LogSeverity.success,
        );
      } else {
        _lastSmsStatus = backupStatus;
        _appendLog(
          '00:02',
          'Backup #2 also failed (${backupStatus.wireCode}) -> tap CALL NOW.',
          LogSeverity.critical,
        );
      }
    } else {
      _appendLog(
        '00:01',
        'SMS FAILED (${primaryStatus.wireCode}) -> elevating CALL NOW.',
        LogSeverity.critical,
      );
    }

    _startActiveTimers(currentSession);
    _startEvidenceCapture(currentSession);
    notifyListeners();
  }

  Future<void> _startEvidenceCapture(int session) async {
    _isCapturingEvidence = true;
    final audioClip = await _evidenceVault.startSilentAudioCapture(
      isOffline: _simulateNoData,
    );
    if (session != _sessionId || _mode != SosMode.active) return;

    _vaultClips.insert(0, audioClip);
    _appendLog(
      '00:02',
      'Evidence capture started -> encrypted chunk ${audioClip.syncState == EvidenceSyncState.synced ? 'synced' : 'queued'}.',
      LogSeverity.info,
    );
    notifyListeners();

    _snapshotTimer?.cancel();
    _snapshotTimer = Timer.periodic(evidenceSnapshotInterval, (_) async {
      if (session != _sessionId || _mode != SosMode.active) return;
      final snap = await _evidenceVault.capturePeriodicSnapshot(
        index: ++_snapshotCounter,
        isOffline: _simulateNoData,
      );
      if (session != _sessionId || _mode != SosMode.active) return;
      _vaultClips.insert(0, snap);
      notifyListeners();
    });
  }

  Future<void> _syncPendingVaultClips() async {
    final pendingClips = _vaultClips
        .where((c) => c.syncState == EvidenceSyncState.queuedOffline)
        .toList();
    if (pendingClips.isEmpty) return;

    final results = await Future.wait<EvidenceSyncState>(
      pendingClips.map(
        (clip) => _evidenceVault.uploadEncryptedClip(
          clip,
          isOffline: _simulateNoData,
        ),
      ),
    );
    if (_disposed) return;

    bool changed = false;
    for (int k = 0; k < pendingClips.length; k++) {
      final clipId = pendingClips[k].id;
      final idx = _vaultClips.indexWhere((c) => c.id == clipId);
      if (idx != -1 && _vaultClips[idx].syncState != results[k]) {
        _vaultClips[idx] = _vaultClips[idx].copyWith(syncState: results[k]);
        changed = true;
      }
    }
    if (changed && !_disposed) notifyListeners();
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
    final notifyBackup = _backupContactAlerted && _backupPhone.isNotEmpty;
    _sessionId++;
    _stopTimers();
    await _evidenceVault.stopAudioCapture();
    _isCapturingEvidence = false;
    _simulateRouteDeviation = false;

    final status = await _sosService.sendSms(
      phone: _emergencyPhone,
      message: safeFollowUpSms,
    );
    if (notifyBackup) {
      await _sosService.sendSms(
        phone: _backupPhone,
        message: safeFollowUpSms,
      );
    }

    _mode = SosMode.idle;
    if (_incidentHistory.isNotEmpty) {
      _incidentHistory[0] = _incidentHistory[0].copyWith(
        status: SosIncidentStatus.resolved,
        durationSeconds: _activeSeconds,
      );
    }
    _lastLocation = null;
    _nearestLandmark = null;
    _batteryLevel = null;
    _lastSmsStatus = null;
    _smsPayload = '';
    _isEscalated = false;
    _followUpSmsSent = false;
    _backupContactAlerted = false;
    _isStealthMode = false;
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
      if (_incidentHistory.isNotEmpty) {
        _incidentHistory[0] = _incidentHistory[0].copyWith(escalated: true);
      }
      final stamp = _formatElapsed(escalationDelay.inSeconds);
      _appendLog(
        stamp,
        "No 'I'm Safe' after ${escalationDelay.inSeconds}s -> ESCALATED. Highlighting CALL NOW.",
        LogSeverity.critical,
      );
      notifyListeners();

      if (autoFollowUpSmsOnEscalation && _lastSmsStatus == SmsStatus.sent) {
        final targetPhone =
            (!_backupContactAlerted && _backupPhone.isNotEmpty)
                ? _backupPhone
                : _emergencyPhone;
        final isBackupCascade = targetPhone == _backupPhone &&
            !_backupContactAlerted &&
            _backupPhone.isNotEmpty;

        final followUp = await _sosService.sendSms(
          phone: targetPhone,
          message: isBackupCascade
              ? 'SOS CASCADE: $_smsPayload'
              : 'SOS ESCALATION: Still need help. Please call me now.',
        );
        if (session != _sessionId || _mode != SosMode.active) return;
        if (followUp.isSuccess) {
          _followUpSmsSent = true;
          if (isBackupCascade) _backupContactAlerted = true;
          _appendLog(
            _formatElapsed(_activeSeconds < escalationDelay.inSeconds
                ? escalationDelay.inSeconds
                : _activeSeconds),
            isBackupCascade
                ? 'Escalation cascaded to Backup #2 ($_backupPhone).'
                : 'Follow-up escalation SMS sent to $_emergencyPhone.',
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
    _snapshotTimer?.cancel();
    _snapshotTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTimers();
    _reachSafeTimer?.cancel();
    _reachSafeTimer = null;
    _evidenceVault.stopAudioCapture();
    super.dispose();
  }
}
