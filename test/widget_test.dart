import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereach/main.dart';
import 'package:safereach/services/orchestrator.dart';
import 'package:safereach/services/sos_service.dart';

class _FakeSosService implements PlatformSosService {
  _FakeSosService({
    this.smsResult = SmsStatus.sent,
  });

  final SmsStatus smsResult;

  final List<String> sentMessages = <String>[];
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
    sentMessages.add(message);
    return smsResult;
  }

  @override
  Future<CallDispatchResult> callEmergency(String phone) async {
    callCount++;
    return CallDispatchResult.actionCall;
  }

  @override
  Future<void> requestPermissions() async {}
}

void main() {
  test('SosOrchestrator builds <160 char payloads and handles escalation', () async {
    final fake = _FakeSosService();
    final orchestrator = SosOrchestrator(
      sosService: fake,
      escalationDelay: const Duration(milliseconds: 60),
    );
    addTearDown(orchestrator.dispose);

    await orchestrator.triggerSos();
    expect(orchestrator.isActive, isTrue);
    expect(orchestrator.lastSmsStatus, SmsStatus.sent);
    expect(orchestrator.smsPayload.length, lessThanOrEqualTo(160));
    expect(orchestrator.smsPayload, contains('https://maps.google.com/?q=1.3521,103.8198'));
    expect(orchestrator.decisionLog.length, 2);

    // Wait for autonomous escalation
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(orchestrator.isEscalated, isTrue);
    expect(orchestrator.followUpSmsSent, isTrue);
    expect(fake.sentMessages.length, 2);

    // Cancel with I'm Safe
    final cancelStatus = await orchestrator.cancelWithImSafe();
    expect(cancelStatus, SmsStatus.sent);
    expect(orchestrator.isIdle, isTrue);
    expect(fake.sentMessages.last, "I'm safe now.");
  });

  test('SosOrchestrator falls back cleanly when GPS returns null', () async {
    final fake = _FakeSosService(smsResult: SmsStatus.failedNoSim);
    final orchestrator = SosOrchestrator(
      sosService: fake,
      escalationDelay: const Duration(seconds: 15),
    );
    addTearDown(orchestrator.dispose);

    orchestrator.setUseDemoCoords(false);
    await orchestrator.triggerSos();

    expect(orchestrator.lastLocation, isNull);
    expect(orchestrator.smsPayload, contains('Location unavailable - call me'));
    expect(orchestrator.lastSmsStatus, SmsStatus.failedNoSim);
  });

  testWidgets('SafeReach HUD renders idle screen and Demo Controls sheet',
      (WidgetTester tester) async {
    final orchestrator = SosOrchestrator(sosService: _FakeSosService());
    addTearDown(orchestrator.dispose);

    await tester.pumpWidget(SafeReachApp(orchestrator: orchestrator));
    await tester.pump();

    expect(find.text('SAFEREACH'), findsOneWidget);
    expect(find.text('ONLINE'), findsOneWidget);
    expect(find.text('HOLD SOS'), findsOneWidget);
    expect(find.text('Offline Quick-Action Card'), findsOneWidget);

    // Open Demo Controls and toggle Simulate No Data
    await tester.tap(find.byTooltip('Demo Controls'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Demo Controls'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(orchestrator.simulateNoData, isTrue);
    expect(find.text('SMS ONLY'), findsOneWidget);
  });
}
