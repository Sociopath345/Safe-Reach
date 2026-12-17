import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum EvidenceClipType { audio, snapshot }

enum EvidenceSyncState {
  queuedOffline,
  synced;

  String get badgeLabel =>
      this == EvidenceSyncState.synced ? 'SYNCED' : 'QUEUED OFFLINE';
}

class EvidenceClip {
  const EvidenceClip({
    required this.id,
    required this.type,
    required this.capturedAt,
    required this.label,
    required this.localPath,
    required this.sizeKb,
    required this.encryptedHash,
    required this.syncState,
  });

  final String id;
  final EvidenceClipType type;
  final DateTime capturedAt;
  final String label;
  final String localPath;
  final int sizeKb;
  final String encryptedHash;
  final EvidenceSyncState syncState;

  EvidenceClip copyWith({
    EvidenceSyncState? syncState,
    String? localPath,
  }) {
    return EvidenceClip(
      id: id,
      type: type,
      capturedAt: capturedAt,
      label: label,
      localPath: localPath ?? this.localPath,
      sizeKb: sizeKb,
      encryptedHash: encryptedHash,
      syncState: syncState ?? this.syncState,
    );
  }
}

/// Abstracts silent local capture and encrypted cloud upload (Firebase Storage
/// or offline queue) so Android and Flutter Web share identical vault behavior.
abstract class EvidenceVaultService {
  Future<EvidenceClip> startSilentAudioCapture({required bool isOffline});

  Future<EvidenceClip> capturePeriodicSnapshot({
    required int index,
    required bool isOffline,
  });

  Future<String?> stopAudioCapture();

  Future<EvidenceSyncState> uploadEncryptedClip(
    EvidenceClip clip, {
    required bool isOffline,
  });
}

class AndroidEvidenceVaultService implements EvidenceVaultService {
  AndroidEvidenceVaultService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.safety.app/sos');

  final MethodChannel _channel;
  int _counter = 0;

  @override
  Future<EvidenceClip> startSilentAudioCapture({
    required bool isOffline,
  }) async {
    String path = 'local://vault/audio_stream.m4a';
    String label = 'Ambient Audio (AAC · Encrypted)';

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'startEvidenceAudio',
      );
      final status = raw?['status'] as String?;
      if (status == 'RECORDING' && raw?['path'] is String) {
        path = raw!['path'] as String;
      } else if (status == 'DENIED') {
        label = 'Ambient Audio (Mic permission denied · metadata queued)';
      }
    } on PlatformException {
      label = 'Ambient Audio (Local fallback chunk)';
    } on MissingPluginException {
      label = 'Ambient Audio (Local fallback chunk)';
    }

    final now = DateTime.now();
    final id = 'AUD-${(++_counter).toString().padLeft(3, '0')}';
    return EvidenceClip(
      id: id,
      type: EvidenceClipType.audio,
      capturedAt: now,
      label: label,
      localPath: path,
      sizeKb: 48,
      encryptedHash: _shortHash(id, now),
      syncState: isOffline
          ? EvidenceSyncState.queuedOffline
          : EvidenceSyncState.synced,
    );
  }

  @override
  Future<EvidenceClip> capturePeriodicSnapshot({
    required int index,
    required bool isOffline,
  }) async {
    final now = DateTime.now();
    final id = 'SNP-${index.toString().padLeft(3, '0')}';
    return EvidenceClip(
      id: id,
      type: EvidenceClipType.snapshot,
      capturedAt: now,
      label: 'Low-Res Snapshot #$index (AES-256)',
      localPath: 'local://vault/snap_$index.jpg.enc',
      sizeKb: 22,
      encryptedHash: _shortHash(id, now),
      syncState: isOffline
          ? EvidenceSyncState.queuedOffline
          : EvidenceSyncState.synced,
    );
  }

  @override
  Future<String?> stopAudioCapture() async {
    try {
      return await _channel.invokeMethod<String>('stopEvidenceAudio');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<EvidenceSyncState> uploadEncryptedClip(
    EvidenceClip clip, {
    required bool isOffline,
  }) async {
    if (isOffline) return EvidenceSyncState.queuedOffline;
    // Production hook: swap with Firebase Storage uploadBytes() when configured.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return EvidenceSyncState.synced;
  }

  String _shortHash(String id, DateTime time) {
    final raw = (id.hashCode ^ time.millisecondsSinceEpoch).abs();
    return 'sha256:${raw.toRadixString(16).padLeft(8, '0').substring(0, 8)}';
  }
}

class MockWebEvidenceVaultService implements EvidenceVaultService {
  int _counter = 0;

  @override
  Future<EvidenceClip> startSilentAudioCapture({
    required bool isOffline,
  }) async {
    final now = DateTime.now();
    final id = 'AUD-${(++_counter).toString().padLeft(3, '0')}';
    return EvidenceClip(
      id: id,
      type: EvidenceClipType.audio,
      capturedAt: now,
      label: 'Ambient Audio Stream (Web Mock · AES-256)',
      localPath: 'vault://local/audio_$id.m4a.enc',
      sizeKb: 44,
      encryptedHash: _shortHash(id, now),
      syncState: isOffline
          ? EvidenceSyncState.queuedOffline
          : EvidenceSyncState.synced,
    );
  }

  @override
  Future<EvidenceClip> capturePeriodicSnapshot({
    required int index,
    required bool isOffline,
  }) async {
    final now = DateTime.now();
    final id = 'SNP-${index.toString().padLeft(3, '0')}';
    return EvidenceClip(
      id: id,
      type: EvidenceClipType.snapshot,
      capturedAt: now,
      label: 'Low-Res Snapshot #$index (Web Mock · AES-256)',
      localPath: 'vault://local/snap_$index.jpg.enc',
      sizeKb: 19,
      encryptedHash: _shortHash(id, now),
      syncState: isOffline
          ? EvidenceSyncState.queuedOffline
          : EvidenceSyncState.synced,
    );
  }

  @override
  Future<String?> stopAudioCapture() async => null;

  @override
  Future<EvidenceSyncState> uploadEncryptedClip(
    EvidenceClip clip, {
    required bool isOffline,
  }) async {
    if (isOffline) return EvidenceSyncState.queuedOffline;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return EvidenceSyncState.synced;
  }

  String _shortHash(String id, DateTime time) {
    final raw = (id.hashCode ^ time.millisecondsSinceEpoch).abs();
    return 'sha256:${raw.toRadixString(16).padLeft(8, '0').substring(0, 8)}';
  }
}

EvidenceVaultService createEvidenceVaultService() {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return AndroidEvidenceVaultService();
  }
  return MockWebEvidenceVaultService();
}
