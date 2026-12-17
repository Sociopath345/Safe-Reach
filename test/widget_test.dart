import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:safereach/main.dart';
import 'package:safereach/services/evidence_vault_service.dart';
import 'package:safereach/services/orchestrator.dart';
import 'package:safereach/services/sos_service.dart';

class _FakeSosService implements PlatformSosService {
  final List<({String phone, String message})> sentLog =
      <({String phone, String message})>[];
  final List<String> spokenLines = <String>[];
  int callCount = 0;

  @override
  bool get isNativeAndroid => false;

  @override
  Future<LocationFix?> getLocationWithFallback({
    required bool useDemoCoords,
    int timeoutMs = 3500,
  }) async {
    if (useDemoCoords) {
      return const LocationFix(
        latitude: 1.3521,
        longitude: 103.8198,
        source: LocationSource.demo,
      );
    }
    return null;
  }

  @override
  Future<SmsStatus> sendSms({
    required String phone,
    required String message,
  }) async {
    sentLog.add((phone: phone, message: message));
    return SmsStatus.sent;
  }

  @override
  Future<CallDispatchResult> callEmergency(String phone) async {
    callCount++;
    return CallDispatchResult.actionCall;
  }

  @override
  Future<int?> getBatteryLevel() async => 24;

  @override
  Future<bool> speakOffline(String text) async {
    spokenLines.add(text);
    return true;
  }

  @override
  Future<void> stopSpeaking() async {}

  @override
  Future<void> requestPermissions() async {}
}

void main() {
  test('SosOrchestrator packs offline landmark + battery <160 chars, captures vault, and cascades',
      () async {
    final fake = _FakeSosService();
    final orchestrator = SosOrchestrator(
      sosService: fake,
      evidenceVaultService: MockWebEvidenceVaultService(),
      escalationDelay: const Duration(milliseconds: 60),
      evidenceSnapshotInterval: const Duration(milliseconds: 40),
    );
    addTearDown(orchestrator.dispose);

    orchestrator.setSimulateNoData(true);
    await orchestrator.triggerSos();
    expect(orchestrator.isActive, isTrue);
    expect(orchestrator.lastSmsStatus, SmsStatus.sent);
    expect(orchestrator.smsPayload.length, lessThanOrEqualTo(160));
    expect(orchestrator.smsPayload, contains('Near Central SG'));
    expect(orchestrator.smsPayload, contains('Bat:24%'));

    // Wait for silent evidence capture + escalation cascade
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(orchestrator.isEscalated, isTrue);
    expect(orchestrator.backupContactAlerted, isTrue);
    expect(orchestrator.vaultClips, isNotEmpty);
    expect(orchestrator.vaultOverallSyncState, EvidenceSyncState.queuedOffline);

    // Coming back online syncs queued offline clips
    orchestrator.setSimulateNoData(false);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(orchestrator.vaultOverallSyncState, EvidenceSyncState.synced);

    // Cancel with I'm Safe notifies both Primary and Backup
    final cancelStatus = await orchestrator.cancelWithImSafe();
    expect(cancelStatus, SmsStatus.sent);
    expect(orchestrator.isIdle, isTrue);
    expect(fake.sentLog.last.message, "I'm safe now.");
  });

  test('Reach-Safe timer expiry and route deviation auto-fire SOS pipeline',
      () async {
    final fake = _FakeSosService();
    final orchestrator = SosOrchestrator(
      sosService: fake,
      evidenceVaultService: MockWebEvidenceVaultService(),
      escalationDelay: const Duration(seconds: 15),
    );
    addTearDown(orchestrator.dispose);

    // Route deviation auto-fires SOS
    orchestrator.setSimulateRouteDeviation(true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(orchestrator.isActive, isTrue);
    expect(
      orchestrator.decisionLog.first.message,
      contains('Route deviation detected'),
    );

    await orchestrator.cancelWithImSafe();
    expect(orchestrator.isIdle, isTrue);

    // Reach-Safe timer expiry auto-fires SOS
    orchestrator.startReachSafeTimer(const Duration(seconds: 1));
    expect(orchestrator.isReachSafeActive, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 1150));
    expect(orchestrator.isActive, isTrue);
    expect(
      orchestrator.decisionLog.first.message,
      contains('Reach-Safe timer expired'),
    );
  });

  test('SosOrchestrator cascades immediately when Primary #1 carrier fails',
      () async {
    final fake = _FakeSosService();
    final orchestrator = SosOrchestrator(
      sosService: fake,
      evidenceVaultService: MockWebEvidenceVaultService(),
      escalationDelay: const Duration(seconds: 15),
    );
    addTearDown(orchestrator.dispose);

    orchestrator.setSimulatePrimaryFailure(true);
    await orchestrator.triggerSos();

    expect(orchestrator.isActive, isTrue);
    expect(orchestrator.backupContactAlerted, isTrue);
    expect(orchestrator.lastSmsStatus, SmsStatus.sent);
    expect(fake.sentLog.length, 1);
    expect(fake.sentLog.first.phone, orchestrator.backupPhone);
  });

  testWidgets('SafeReach HUD renders Reach-Safe bar, Fake Call overlay, and Demo Controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 880);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fake = _FakeSosService();
    final orchestrator = SosOrchestrator(
      sosService: fake,
      evidenceVaultService: MockWebEvidenceVaultService(),
    );
    addTearDown(orchestrator.dispose);

    await tester.pumpWidget(SafeReachApp(orchestrator: orchestrator));
    await tester.pump();

    expect(find.text('SAFEREACH'), findsOneWidget);
    expect(find.text('ONLINE'), findsOneWidget);
    expect(find.text('HOLD SOS'), findsOneWidget);
    expect(find.text('Reach-Safe'), findsOneWidget);
    expect(find.text('10m'), findsOneWidget);
    expect(find.text('Fake Call'), findsOneWidget);

    // Start 10m Reach-Safe timer and extend by +5m
    await tester.tap(find.text('10m'));
    await tester.pump();
    expect(find.text('+5m'), findsOneWidget);
    await tester.tap(find.text('+5m'));
    await tester.pump();
    expect(orchestrator.reachSafeRemaining, const Duration(minutes: 15));
    await tester.tap(find.text("I'm Safe"));
    await tester.pump();
    expect(orchestrator.isReachSafeActive, isFalse);

    // Open Fake Call sheet and trigger Now -> Answer -> End
    await tester.tap(find.text('Fake Call'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('AI Fake Call Escape'), findsOneWidget);

    await tester.tap(find.text('Ring Now (Dad)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Dad'), findsOneWidget);
    expect(find.text('Answer'), findsOneWidget);

    await tester.tap(find.text('Answer'));
    await tester.pump();
    expect(find.text('OFFLINE VOICE ACTIVE'), findsOneWidget);
    expect(fake.spokenLines, isNotEmpty);

    await tester.tap(find.text('End'));
    await tester.pump();
    expect(find.text('HOLD SOS'), findsOneWidget);
  });
}
