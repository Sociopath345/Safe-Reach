import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'services/evidence_vault_service.dart';
import 'services/auth_service.dart';
import 'services/orchestrator.dart';
import 'services/sos_service.dart';
import 'screens/safe_route_screen.dart';
import 'screens/safety_library_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/jarvis_screen.dart';
import 'widgets/fake_call_overlay.dart';
import 'widgets/hold_button.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF040B16),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const SafeReachApp(requireAuthentication: true));
}

class SafeReachApp extends StatelessWidget {
  const SafeReachApp({
    super.key,
    this.orchestrator,
    this.requireAuthentication = false,
  });

  final SosOrchestrator? orchestrator;
  final bool requireAuthentication;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SafeReach',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF040B16),
        colorScheme: const ColorScheme.dark(
          surface: Color(0xFF0B1C31),
          primary: Color(0xFF0E8CD4),
          secondary: Color(0xFFF5A623),
          tertiary: Color(0xFF0E9F8B),
          error: Color(0xFFF43F5E),
        ),
      ),
      home: requireAuthentication
          ? AuthGate(orchestrator: orchestrator)
          : SafeReachHomeScreen(orchestrator: orchestrator),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.orchestrator, this.authService});
  final SosOrchestrator? orchestrator;
  final AuthService? authService;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _authenticated = false;

  @override
  Widget build(BuildContext context) => _authenticated
      ? SafeReachHomeScreen(orchestrator: widget.orchestrator)
      : AuthScreen(
          authService: widget.authService,
          onAuthenticated: (_) => setState(() => _authenticated = true),
        );
}

class SafeReachHomeScreen extends StatefulWidget {
  const SafeReachHomeScreen({super.key, this.orchestrator});

  final SosOrchestrator? orchestrator;

  @override
  State<SafeReachHomeScreen> createState() => _SafeReachHomeScreenState();
}

class _SafeReachHomeScreenState extends State<SafeReachHomeScreen> {
  // Brand palette drawn directly from the SafeReach emblem
  static const Color _bgDeep = Color(0xFF040B16);
  static const Color _surface = Color(0xFF0B1B2E);
  static const Color _surfaceElevated = Color(0xFF10243D);
  static const Color _border = Color(0xFF1A3554);
  static const Color _ocean = Color(0xFF0E8CD4);
  static const Color _teal = Color(0xFF0E9F8B);
  static const Color _amber = Color(0xFFF5A623);
  static const Color _crimson = Color(0xFFF43F5E);
  static const Color _textMuted = Color(0xFF8AA5C2);

  late final SosOrchestrator _orchestrator;
  late final bool _ownsOrchestrator;
  bool _quickActionsExpanded = false;
  bool _historyExpanded = false;
  int _selectedTabIndex = 0;

  // Fake Call Escape state
  FakeCallerPreset _selectedCaller = FakeCallerPreset.dad;
  bool _showFakeCallOverlay = false;
  int _fakeCallCountdown = 0;
  Timer? _fakeCallTimer;

  @override
  void initState() {
    super.initState();
    _ownsOrchestrator = widget.orchestrator == null;
    _orchestrator = widget.orchestrator ?? SosOrchestrator();
    _orchestrator.addListener(_onStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _orchestrator.initializePermissions();
    });
  }

  @override
  void dispose() {
    _fakeCallTimer?.cancel();
    _orchestrator.removeListener(_onStateChanged);
    if (_ownsOrchestrator) {
      _orchestrator.dispose();
    }
    super.dispose();
  }

  void _scheduleFakeCall(FakeCallerPreset caller, int delaySeconds) {
    _fakeCallTimer?.cancel();
    setState(() {
      _selectedCaller = caller;
      _fakeCallCountdown = delaySeconds;
    });

    if (delaySeconds <= 0) {
      setState(() => _showFakeCallOverlay = true);
      return;
    }

    _showToast(
      'Fake Call Scheduled',
      '${caller.displayName} will call in ${delaySeconds}s.',
      accent: _ocean,
    );

    _fakeCallTimer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_fakeCallCountdown <= 1) {
        t.cancel();
        setState(() {
          _fakeCallCountdown = 0;
          _showFakeCallOverlay = true;
        });
      } else {
        setState(() => _fakeCallCountdown--);
      }
    });
  }

  void _openFakeCallSheet() {
    FakeCallerPreset tempCaller = _selectedCaller;
    int tempDelay = 0;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: _border),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF28486B),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    children: <Widget>[
                      Icon(
                        Icons.phone_callback_rounded,
                        color: _ocean,
                        size: 20,
                      ),
                      SizedBox(width: 9),
                      Text(
                        'AI Fake Call Escape',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '100% offline realistic voice escape call.',
                    style: TextStyle(color: _textMuted, fontSize: 11.5),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'CALLER',
                    style: TextStyle(
                      color: _textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: FakeCallerPreset.values.map((preset) {
                      final selected = tempCaller == preset;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Center(child: Text(preset.displayName)),
                            selected: selected,
                            selectedColor: _ocean.withValues(alpha: 0.28),
                            backgroundColor: _bgDeep,
                            side: BorderSide(
                              color: selected ? _ocean : _border,
                            ),
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : _textMuted,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                            onSelected: (_) =>
                                setSheetState(() => tempCaller = preset),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'TRIGGER DELAY',
                    style: TextStyle(
                      color: _textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <int>[0, 10, 30].map((sec) {
                      final selected = tempDelay == sec;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Center(
                              child: Text(sec == 0 ? 'Now' : '${sec}s'),
                            ),
                            selected: selected,
                            selectedColor: _teal.withValues(alpha: 0.25),
                            backgroundColor: _bgDeep,
                            side: BorderSide(color: selected ? _teal : _border),
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : _textMuted,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                            onSelected: (_) =>
                                setSheetState(() => tempDelay = sec),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _ocean,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _scheduleFakeCall(tempCaller, tempDelay);
                      },
                      icon: const Icon(Icons.ring_volume_rounded, size: 18),
                      label: Text(
                        tempDelay == 0
                            ? 'Ring Now (${tempCaller.displayName})'
                            : 'Schedule in ${tempDelay}s (${tempCaller.displayName})',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openEvidenceVaultSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: _border),
      ),
      builder: (BuildContext sheetContext) {
        final clips = _orchestrator.vaultClips;
        final syncState = _orchestrator.vaultOverallSyncState;
        final syncColor = syncState == EvidenceSyncState.synced
            ? _teal
            : _amber;

        return Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF28486B),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  const Icon(Icons.lock_clock_rounded, color: _teal, size: 20),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'Auto-Evidence Vault',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: syncColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: syncColor.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      syncState.badgeLabel,
                      style: TextStyle(
                        color: syncColor,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Encrypted ambient audio & low-res snapshots stored locally and synced when online.',
                style: TextStyle(color: _textMuted, fontSize: 11.5),
              ),
              const SizedBox(height: 14),
              if (clips.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: _bgDeep,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border),
                  ),
                  child: const Text(
                    'No evidence captured yet. Trigger SOS to start silent encrypted capture.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _textMuted, fontSize: 12),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: clips.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final clip = clips[index];
                      final isSynced =
                          clip.syncState == EvidenceSyncState.synced;
                      final badgeColor = isSynced ? _teal : _amber;
                      final hh = clip.capturedAt.hour.toString().padLeft(
                        2,
                        '0',
                      );
                      final mm = clip.capturedAt.minute.toString().padLeft(
                        2,
                        '0',
                      );
                      final ss = clip.capturedAt.second.toString().padLeft(
                        2,
                        '0',
                      );
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _bgDeep,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color:
                                    (clip.type == EvidenceClipType.audio
                                            ? _crimson
                                            : _ocean)
                                        .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                clip.type == EvidenceClipType.audio
                                    ? Icons.mic_rounded
                                    : Icons.photo_camera_outlined,
                                size: 17,
                                color: clip.type == EvidenceClipType.audio
                                    ? _crimson
                                    : _ocean,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    '${clip.id} · ${clip.label}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$hh:$mm:$ss • ${clip.sizeKb} KB • ${clip.encryptedHash}',
                                    style: const TextStyle(
                                      color: _textMuted,
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                clip.syncState.badgeLabel,
                                style: TextStyle(
                                  color: badgeColor,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  void _showToast(String title, String body, {Color accent = _ocean}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          backgroundColor: _surfaceElevated,
          elevation: 12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: accent.withValues(alpha: 0.55)),
          ),
          duration: const Duration(seconds: 3),
          content: Row(
            children: <Widget>[
              Container(
                width: 4,
                height: 32,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }

  Future<void> _handleCallNow() async {
    final result = await _orchestrator.callEmergency();
    switch (result) {
      case CallDispatchResult.actionCall:
        _showToast(
          'Dialing ${_orchestrator.emergencyPhone}',
          'Launched native Android ACTION_CALL.',
          accent: _ocean,
        );
      case CallDispatchResult.actionDial:
        _showToast(
          'Opened Dialer (${_orchestrator.emergencyPhone})',
          'CALL_PHONE permission missing — fell back to ACTION_DIAL.',
          accent: _amber,
        );
      case CallDispatchResult.simulated:
        _showToast(
          'Dialing ${_orchestrator.emergencyPhone} (Web Demo)',
          'On Android this launches native ACTION_CALL / ACTION_DIAL.',
          accent: _ocean,
        );
      case CallDispatchResult.error:
        _showToast(
          'Unable to Open Dialer',
          'Verify the emergency contact number in Demo Controls.',
          accent: _crimson,
        );
    }
  }

  Future<void> _handleSafeCancel() async {
    final phone = _orchestrator.emergencyPhone;
    final status = await _orchestrator.cancelWithImSafe();
    if (status.isSuccess) {
      _showToast(
        "I'm Safe SMS Sent",
        'Follow-up sent to $phone. Alert cleared.',
        accent: _teal,
      );
    } else {
      _showToast(
        'Alert Cleared',
        'Returned to standby (follow-up SMS: ${status.wireCode}).',
        accent: _amber,
      );
    }
  }

  void _openDemoControlsSheet() {
    final phoneController = TextEditingController(
      text: _orchestrator.emergencyPhone,
    );
    final backupController = TextEditingController(
      text: _orchestrator.backupPhone,
    );
    final contactNameController = TextEditingController(
      text: _orchestrator.emergencyContactName,
    );
    final backupNameController = TextEditingController(
      text: _orchestrator.backupContactName,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: _border),
      ),
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return SingleChildScrollView(
              padding: EdgeInsets.only(
                left: 22,
                right: 22,
                top: 12,
                bottom: MediaQuery.of(context).viewInsets.bottom + 26,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFF28486B),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        padding: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _teal.withValues(alpha: 0.7),
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/safereach_emblem.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Demo Controls',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Override network, GPS, failover & contacts',
                              style: TextStyle(
                                color: _textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _border),
                        ),
                        child: Text(
                          _orchestrator.sosService.isNativeAndroid
                              ? 'ANDROID'
                              : 'WEB MOCK',
                          style: const TextStyle(
                            color: Color(0xFF7DD3FC),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _GlassPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Column(
                      children: <Widget>[
                        _DemoToggleRow(
                          icon: Icons.signal_cellular_off_rounded,
                          iconColor: _amber,
                          title: 'Simulate No Data',
                          subtitle: 'Forces offline SMS ONLY mode',
                          value: _orchestrator.simulateNoData,
                          activeColor: _amber,
                          onChanged: (bool val) {
                            _orchestrator.setSimulateNoData(val);
                            setSheetState(() {});
                          },
                        ),
                        const Divider(color: _border, height: 18),
                        _DemoToggleRow(
                          icon: Icons.my_location_rounded,
                          iconColor: _teal,
                          title: 'Use Demo Coords',
                          subtitle: 'Instant fix + offline landmark',
                          value: _orchestrator.useDemoCoords,
                          activeColor: _teal,
                          onChanged: (bool val) {
                            _orchestrator.setUseDemoCoords(val);
                            setSheetState(() {});
                          },
                        ),
                        const Divider(color: _border, height: 18),
                        _DemoToggleRow(
                          icon: Icons.sync_problem_rounded,
                          iconColor: _crimson,
                          title: 'Simulate #1 Carrier Fail',
                          subtitle: 'Tests closed-loop Backup #2 cascade',
                          value: _orchestrator.simulatePrimaryFailure,
                          activeColor: _crimson,
                          onChanged: (bool val) {
                            _orchestrator.setSimulatePrimaryFailure(val);
                            setSheetState(() {});
                          },
                        ),
                        const Divider(color: _border, height: 18),
                        _DemoToggleRow(
                          icon: Icons.alt_route_rounded,
                          iconColor: _amber,
                          title: 'Simulate Route Deviation',
                          subtitle: 'Auto-fires Dead Man Switch SOS',
                          value: _orchestrator.simulateRouteDeviation,
                          activeColor: _amber,
                          onChanged: (bool val) {
                            _orchestrator.setSimulateRouteDeviation(val);
                            setSheetState(() {});
                            if (val) {
                              Navigator.of(sheetContext).pop();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF7DD3FC),
                            side: const BorderSide(color: _border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _openEvidenceVaultSheet();
                          },
                          icon: const Icon(Icons.lock_clock_rounded, size: 16),
                          label: Text(
                            'View Vault (${_orchestrator.vaultClips.length})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF5EEAD4),
                            side: const BorderSide(color: _border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            _scheduleFakeCall(_selectedCaller, 0);
                          },
                          icon: const Icon(
                            Icons.phone_callback_rounded,
                            size: 16,
                          ),
                          label: const Text(
                            'Fake Call Now',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'PRIMARY CONTACT (#1)',
                    style: TextStyle(
                      color: _textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: contactNameController,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: _phoneInputDecoration('Name, for example Mum'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: _phoneInputDecoration('+65 9123 4567'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'BACKUP CASCADE CONTACT (#2)',
                    style: TextStyle(
                      color: _textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          children: <Widget>[
                            TextField(
                              controller: backupNameController,
                              textCapitalization: TextCapitalization.words,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: _phoneInputDecoration(
                                'Name, for example Friend',
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: backupController,
                              keyboardType: TextInputType.phone,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: _phoneInputDecoration(
                                '+95 9 4210 8899',
                              ),
                              onSubmitted: (_) {
                                _saveContactDraft(
                                  contactNameController,
                                  phoneController,
                                  backupNameController,
                                  backupController,
                                );
                                Navigator.of(sheetContext).pop();
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _ocean,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          _saveContactDraft(
                            contactNameController,
                            phoneController,
                            backupNameController,
                            backupController,
                          );
                          Navigator.of(sheetContext).pop();
                        },
                        child: const Text(
                          'Save',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      phoneController.dispose();
      backupController.dispose();
      contactNameController.dispose();
      backupNameController.dispose();
    });
  }

  void _saveContactDraft(
    TextEditingController primaryName,
    TextEditingController primaryPhone,
    TextEditingController backupName,
    TextEditingController backupPhone,
  ) {
    _orchestrator.setEmergencyContactName(primaryName.text);
    _orchestrator.setEmergencyPhone(primaryPhone.text);
    _orchestrator.setBackupContactName(backupName.text);
    _orchestrator.setBackupPhone(backupPhone.text);
  }

  InputDecoration _phoneInputDecoration(String hint) {
    return InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF4F6D8F)),
      prefixIcon: const Icon(Icons.phone_outlined, size: 18, color: _textMuted),
      filled: true,
      fillColor: _bgDeep,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _ocean),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAlert = _orchestrator.isActive;
    final isEscalated = _orchestrator.isEscalated;

    return Scaffold(
      backgroundColor: _bgDeep,
      body: _selectedTabIndex == 1
          ? SafeRouteScreen(
              onSos: _orchestrator.triggerSos,
              isMyanmar: _orchestrator.isMyanmar,
              onToggleLanguage: _orchestrator.toggleLanguage,
            )
          : _selectedTabIndex == 2
          ? JarvisScreen(
              onSos: _orchestrator.triggerSos,
              isMyanmar: _orchestrator.isMyanmar,
            )
          : _selectedTabIndex == 3
          ? SafetyLibraryScreen(
              onSos: _orchestrator.triggerSos,
              isMyanmar: _orchestrator.isMyanmar,
              onToggleLanguage: _orchestrator.toggleLanguage,
              language: _orchestrator.isMyanmar ? 'my' : 'en',
            )
          : Stack(
              children: <Widget>[
                // Dynamic ambient atmospheric lighting
                Positioned.fill(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 500),
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.45),
                        radius: 1.05,
                        colors: isAlert
                            ? <Color>[
                                (isEscalated ? _crimson : _teal).withValues(
                                  alpha: isEscalated ? 0.22 : 0.16,
                                ),
                                const Color(0xFF071425),
                                _bgDeep,
                              ]
                            : <Color>[
                                _ocean.withValues(alpha: 0.16),
                                const Color(0xFF071425),
                                _bgDeep,
                              ],
                      ),
                    ),
                  ),
                ),
                // Subtle secondary warm amber accent glow at bottom-right
                Positioned(
                  bottom: -120,
                  right: -90,
                  child: IgnorePointer(
                    child: Container(
                      width: 260,
                      height: 260,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: <Color>[
                            (_orchestrator.simulateNoData ? _amber : _teal)
                                .withValues(alpha: 0.11),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Column(
                        children: <Widget>[
                          _buildTopHeader(),
                          Expanded(
                            child: LayoutBuilder(
                              builder:
                                  (
                                    BuildContext context,
                                    BoxConstraints constraints,
                                  ) {
                                    return SingleChildScrollView(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        6,
                                        20,
                                        18,
                                      ),
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minHeight: constraints.maxHeight - 24,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: <Widget>[
                                            _buildContactCapsule(),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 14,
                                                  ),
                                              child: AnimatedSwitcher(
                                                duration: const Duration(
                                                  milliseconds: 300,
                                                ),
                                                switchInCurve:
                                                    Curves.easeOutCubic,
                                                switchOutCurve:
                                                    Curves.easeInCubic,
                                                child: _orchestrator.isActive
                                                    ? _buildActiveSosView()
                                                    : _buildIdleView(),
                                              ),
                                            ),
                                            if (_orchestrator
                                                .isIdle) ...<Widget>[
                                              _buildReachSafeAndFakeCallBar(),
                                              const SizedBox(height: 10),
                                            ],
                                            _buildQuickActionCard(),
                                            if (_orchestrator
                                                .incidentHistory
                                                .isNotEmpty) ...<Widget>[
                                              const SizedBox(height: 10),
                                              _buildIncidentHistoryCard(),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Realistic Fake Call full-screen overlay
                if (_showFakeCallOverlay)
                  Positioned.fill(
                    child: FakeCallOverlay(
                      caller: _selectedCaller,
                      sosService: _orchestrator.sosService,
                      onDismiss: () {
                        if (mounted) {
                          setState(() => _showFakeCallOverlay = false);
                        }
                      },
                    ),
                  ),
                // Ultra-discreet Stealth Dim overlay during Active SOS
                if (_orchestrator.isActive && _orchestrator.isStealthMode)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _orchestrator.setStealthMode(false),
                      child: Container(
                        color: const Color(0xFA02050A),
                        child: SafeArea(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.visibility_off_rounded,
                                  size: 26,
                                  color: Colors.white.withValues(alpha: 0.2),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  '00:${_orchestrator.activeSeconds.toString().padLeft(2, '0')}',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.35),
                                    fontFamily: 'monospace',
                                    fontSize: 28,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 3,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _orchestrator.isMyanmar
                                      ? 'မျက်နှာပြင်ပြန်ဖော်ရန် နှိပ်ပါ'
                                      : 'Stealth active • Tap anywhere to reveal',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.24),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedTabIndex = index);
        },
        backgroundColor: _surface,
        indicatorColor: _teal.withValues(alpha: 0.2),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map_rounded),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book_rounded),
            label: 'A Yeik',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'Library',
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader() {
    final isOffline = _orchestrator.simulateNoData;
    final my = _orchestrator.isMyanmar;
    final statusColor = isOffline ? _amber : _teal;
    final statusLabel = isOffline
        ? (my ? 'SMS သာ' : 'SMS ONLY')
        : (my ? 'အွန်လိုင်း' : 'ONLINE');

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
      child: Row(
        children: <Widget>[
          // Luminous emblem badge
          Container(
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[_ocean, _teal, _amber],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: _ocean.withValues(alpha: 0.35),
                  blurRadius: 12,
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/images/safereach_emblem.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 9),
          const Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'SAFEREACH',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.3,
                    height: 1.05,
                  ),
                ),
                SizedBox(height: 1),
                Text(
                  'ဘေးကင်းလက်လှမ်း',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF7FB8D8),
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          // 1-tap EN / Myanmar bilingual switcher
          InkWell(
            onTap: _orchestrator.toggleLanguage,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: _surface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _border),
              ),
              child: Text(
                my ? 'EN' : 'မြန်မာ',
                style: const TextStyle(
                  color: Color(0xFF7DD3FC),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Live status telemetry pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: statusColor.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: statusColor.withValues(alpha: 0.8),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          // Demo Controls button
          IconButton(
            tooltip: 'Demo Controls',
            onPressed: _openDemoControlsSheet,
            style: IconButton.styleFrom(
              backgroundColor: _surface.withValues(alpha: 0.9),
              foregroundColor: const Color(0xFFCBD5E1),
              side: const BorderSide(color: _border),
              minimumSize: const Size(34, 34),
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.tune_rounded, size: 17),
          ),
        ],
      ),
    );
  }

  Widget _buildContactCapsule() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openDemoControlsSheet,
        borderRadius: BorderRadius.circular(18),
        child: _GlassPanel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      _ocean.withValues(alpha: 0.25),
                      _teal.withValues(alpha: 0.18),
                    ],
                  ),
                  border: Border.all(color: _ocean.withValues(alpha: 0.45)),
                ),
                child: const Icon(
                  Icons.person_pin_circle_rounded,
                  color: Color(0xFF7DD3FC),
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Flexible(
                          child: Text(
                            'EMERGENCY CONTACT',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _textMuted,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: _teal,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'SIM READY',
                          style: TextStyle(
                            color: _teal,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_orchestrator.emergencyContactName} · ${_orchestrator.emergencyPhone}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: _bgDeep.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: Text(
                  _orchestrator.sosService.isNativeAndroid
                      ? 'SmsManager'
                      : 'Web Demo',
                  style: const TextStyle(
                    color: _textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIdleView() {
    final my = _orchestrator.isMyanmar;
    return Column(
      key: const ValueKey<String>('idle_view'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _buildReadinessCard(),
        const SizedBox(height: 14),
        HoldSosButton(
          isDispatching: _orchestrator.isDispatching,
          onTriggered: _orchestrator.triggerSos,
          idleLabel: my ? 'SOS ဖိထားပါ' : 'HOLD SOS',
          holdingLabel: my ? 'ပို့နေသည်...' : 'CHARGING',
          subLabel: my ? '၁.၅ စက္ကန့်ဖိပါ' : '1.5s HOLD',
          dispatchingLabel: my ? 'ပို့ဆောင်နေသည်' : 'DISPATCHING',
        ),
        const SizedBox(height: 18),
        // Compact telemetry readiness chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: <Widget>[
            _TelemetryChip(
              icon: Icons.my_location_rounded,
              label: _orchestrator.useDemoCoords
                  ? 'DEMO GPS + LANDMARK'
                  : 'GPS + FALLBACK',
              color: _teal,
            ),
            _TelemetryChip(
              icon: Icons.sms_outlined,
              label: _orchestrator.simulateNoData
                  ? 'OFFLINE CELLULAR SMS'
                  : '2-CONTACT CASCADE',
              color: _orchestrator.simulateNoData ? _amber : _ocean,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          my
              ? 'တည်နေရာနှင့် ဘက်ထရီ SMS ပို့ရန် ၁.၅ စက္ကန့်ဖိထားပါ။\nထို့နောက် တစ်ချက်နှိပ် ဖုန်းခေါ်ဆိုနိုင်ပါသည်။'
              : 'Press & hold 1.5s to transmit GPS + battery SMS,\nthen unlock immediate one-tap voice call.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _textMuted, fontSize: 12, height: 1.5),
        ),
      ],
    );
  }

  Widget _buildReadinessCard() {
    final my = _orchestrator.isMyanmar;
    final backupReady = _orchestrator.backupPhone.isNotEmpty;
    return _GlassPanel(
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
      borderColor: _teal.withValues(alpha: 0.34),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _teal.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: _teal.withValues(alpha: 0.42)),
            ),
            child: const Icon(Icons.shield_outlined, color: _teal, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  my
                      ? 'ဘေးကင်းရေးအစီအစဉ် အသင့်ဖြစ်ပါပြီ'
                      : 'Your safety plan is ready',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  my ? 'SOS ဖိထားပါက ယုံကြည်ရသူထံ SMS ပို့မည်။' : 'Hold SOS to share your location with someone you trust.',
                  style: const TextStyle(
                    color: _textMuted,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            backupReady
                ? Icons.check_circle_rounded
                : Icons.info_outline_rounded,
            color: backupReady ? _teal : _amber,
            size: 19,
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSosView() {
    final my = _orchestrator.isMyanmar;
    final smsStatus = _orchestrator.lastSmsStatus ?? SmsStatus.error;
    final smsOk = smsStatus.isSuccess;
    final isEscalated = _orchestrator.isEscalated;
    final bannerColor = smsOk ? _teal : _crimson;
    final bannerTitle = smsOk
        ? (_orchestrator.backupContactAlerted &&
                  _orchestrator.simulatePrimaryFailure
              ? (my ? 'အရန်ဖုန်း #2 သို့ ပို့ပြီး' : 'FAILOVER #2 SENT')
              : (_orchestrator.simulateNoData
                    ? (my
                          ? 'SMS ပို့ပြီး · အော့ဖ်လိုင်း'
                          : 'SMS SENT · OFFLINE')
                    : (my ? 'SMS ပို့ပြီး' : 'SMS SENT')))
        : (my ? 'SMS မအောင်မြင် — ဖုန်းခေါ်ပါ' : 'SMS FAILED — TAP TO CALL');
    final bannerSubtitle = smsOk
        ? (_orchestrator.backupContactAlerted
              ? 'Alerted ${_orchestrator.emergencyContactName} & ${_orchestrator.backupContactName}'
              : 'Confirmed via carrier to ${_orchestrator.emergencyContactName}')
        : smsStatus.userMessage;

    final highlightCall = isEscalated || !smsOk;
    final secondsRemaining = (15 - _orchestrator.activeSeconds).clamp(0, 15);

    return Column(
      key: const ValueKey<String>('active_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Unified Hero Confirmation + Payload Glass Card
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: _surface.withValues(alpha: 0.9),
            border: Border.all(
              color: bannerColor.withValues(alpha: 0.55),
              width: 1.2,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: bannerColor.withValues(alpha: 0.16),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Top confirmation strip
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: bannerColor.withValues(alpha: 0.13),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(19),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bannerColor.withValues(alpha: 0.22),
                        border: Border.all(
                          color: bannerColor.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Icon(
                        smsOk
                            ? Icons.check_rounded
                            : Icons.priority_high_rounded,
                        color: bannerColor,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            bannerTitle,
                            style: TextStyle(
                              color: bannerColor,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            bannerSubtitle,
                            style: const TextStyle(
                              color: Color(0xFFD6E4F0),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Stealth Dim Mode',
                      onPressed: () => _orchestrator.setStealthMode(true),
                      style: IconButton.styleFrom(
                        backgroundColor: _bgDeep.withValues(alpha: 0.45),
                        foregroundColor: const Color(0xFFCBD5E1),
                        minimumSize: const Size(34, 34),
                        padding: EdgeInsets.zero,
                      ),
                      icon: const Icon(Icons.visibility_off_outlined, size: 17),
                    ),
                  ],
                ),
              ),
              // Exact SMS payload preview
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          'PAYLOAD · ${_orchestrator.lastLocation?.sourceLabel.toUpperCase() ?? 'NO GPS'}',
                          style: const TextStyle(
                            color: _textMuted,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _teal.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${_orchestrator.smsPayload.length}/160 GSM-7',
                            style: const TextStyle(
                              color: Color(0xFF5EEAD4),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: _bgDeep.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: _border),
                      ),
                      child: SelectableText(
                        _orchestrator.smsPayload,
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    // Compact Auto-Evidence Vault status + View Vault chip
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.fiber_manual_record_rounded,
                          size: 9,
                          color: _orchestrator.isCapturingEvidence
                              ? _crimson
                              : _textMuted,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'VAULT · ${_orchestrator.vaultClips.length} encrypted',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (_orchestrator.vaultOverallSyncState ==
                                            EvidenceSyncState.synced
                                        ? _teal
                                        : _amber)
                                    .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _orchestrator.vaultOverallSyncState.badgeLabel,
                            style: TextStyle(
                              color:
                                  _orchestrator.vaultOverallSyncState ==
                                      EvidenceSyncState.synced
                                  ? const Color(0xFF5EEAD4)
                                  : _amber,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        InkWell(
                          onTap: _openEvidenceVaultSheet,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _ocean.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _ocean.withValues(alpha: 0.45),
                              ),
                            ),
                            child: const Text(
                              'View Vault',
                              style: TextStyle(
                                color: Color(0xFF7DD3FC),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Prominent Hero CALL NOW CTA
        AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: highlightCall
                  ? const <Color>[Color(0xFFF43F5E), Color(0xFFBE123C)]
                  : const <Color>[Color(0xFF0E8CD4), Color(0xFF0369A1)],
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: (highlightCall ? _crimson : _ocean).withValues(
                  alpha: highlightCall ? 0.5 : 0.35,
                ),
                blurRadius: highlightCall ? 24 : 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _handleCallNow,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                      child: const Icon(
                        Icons.call_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          isEscalated
                              ? (my
                                    ? 'အရေးပေါ် — ယခုဖုန်းခေါ်ပါ'
                                    : 'ESCALATED — CALL NOW')
                              : (my ? 'ယခုဖုန်းခေါ်ပါ' : 'CALL NOW'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.9,
                          ),
                        ),
                        Text(
                          'Direct voice line to ${_orchestrator.emergencyPhone}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Agentic Orchestrator Mission Timeline
        _GlassPanel(
          borderColor: isEscalated ? _amber.withValues(alpha: 0.7) : _border,
          padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  const Row(
                    children: <Widget>[
                      Icon(Icons.hub_rounded, size: 14, color: _ocean),
                      SizedBox(width: 6),
                      Text(
                        'SOS ORCHESTRATOR',
                        style: TextStyle(
                          color: Color(0xFF7DD3FC),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: (isEscalated ? _amber : _ocean).withValues(
                        alpha: 0.14,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isEscalated
                          ? 'ESCALATED'
                          : 'ESCALATES IN ${secondsRemaining}s',
                      style: TextStyle(
                        color: isEscalated ? _amber : _textMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              ..._orchestrator.decisionLog.asMap().entries.map((entry) {
                final item = entry.value;
                final isLast =
                    entry.key == _orchestrator.decisionLog.length - 1;
                final dotColor = switch (item.severity) {
                  LogSeverity.info => _ocean,
                  LogSeverity.success => _teal,
                  LogSeverity.warning => _amber,
                  LogSeverity.critical => _crimson,
                };
                final textColor = switch (item.severity) {
                  LogSeverity.info => const Color(0xFFD6E4F0),
                  LogSeverity.success => const Color(0xFF5EEAD4),
                  LogSeverity.warning => _amber,
                  LogSeverity.critical => const Color(0xFFFDA4AF),
                };

                return Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: dotColor.withValues(alpha: 0.6),
                                blurRadius: 5,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '[${item.timestamp}]',
                        style: const TextStyle(
                          color: _textMuted,
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.message,
                          style: TextStyle(
                            color: textColor,
                            fontFamily: 'monospace',
                            fontSize: 10.8,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Hold I'm Safe to Cancel (1.5s)
        HoldSafeButton(
          onConfirmed: _handleSafeCancel,
          idleLabel: my
              ? '၁.၅ စက္ကန့်ဖိ — ဘေးကင်းပြီ (SMS ပို့)'
              : "Hold 1.5s — I'm Safe (Send SMS)",
          holdingLabel: my
              ? 'ဘေးကင်းကြောင်း အတည်ပြုရန် ဆက်ဖိထားပါ...'
              : 'Keep holding to confirm safe...',
        ),
      ],
    );
  }

  Widget _buildReachSafeAndFakeCallBar() {
    final remaining = _orchestrator.reachSafeRemaining;
    final isTimerOn = remaining != null;

    String formatTimer(Duration d) {
      final mins = d.inMinutes.toString().padLeft(2, '0');
      final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
      return '$mins:$secs';
    }

    return _GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      borderColor: isTimerOn ? _amber.withValues(alpha: 0.55) : _border,
      child: Row(
        children: <Widget>[
          Icon(
            isTimerOn ? Icons.timer_rounded : Icons.timer_outlined,
            size: 16,
            color: isTimerOn ? _amber : _teal,
          ),
          const SizedBox(width: 7),
          if (!isTimerOn) ...<Widget>[
            const Text(
              'Reach-Safe',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <int>[10, 20, 30].map((mins) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: InkWell(
                        onTap: () => _orchestrator.startReachSafeTimer(
                          Duration(minutes: mins),
                        ),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _bgDeep,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _border),
                          ),
                          child: Text(
                            '${mins}m',
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ] else ...<Widget>[
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    Text(
                      formatTimer(remaining),
                      style: const TextStyle(
                        color: _amber,
                        fontFamily: 'monospace',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 7),
                    InkWell(
                      onTap: () => _orchestrator.extendReachSafeTimer(
                        const Duration(minutes: 5),
                      ),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _ocean.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _ocean.withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Text(
                          '+5m',
                          style: TextStyle(
                            color: Color(0xFF7DD3FC),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    InkWell(
                      onTap: _orchestrator.stopReachSafeTimer,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _teal.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _teal.withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Text(
                          "I'm Safe",
                          style: TextStyle(
                            color: Color(0xFF5EEAD4),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(width: 6),
          // Discreet Fake Call button
          InkWell(
            onTap: _openFakeCallSheet,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: _surfaceElevated,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _fakeCallCountdown > 0 ? _ocean : _border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.phone_callback_rounded,
                    size: 13,
                    color: Color(0xFF7DD3FC),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _fakeCallCountdown > 0
                        ? '${_fakeCallCountdown}s'
                        : 'Fake Call',
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionCard() {
    final my = _orchestrator.isMyanmar;
    return Material(
      color: _surface.withValues(alpha: 0.86),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _border),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _quickActionsExpanded,
          onExpansionChanged: (bool expanded) {
            setState(() => _quickActionsExpanded = expanded);
          },
          tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(15, 0, 15, 14),
          iconColor: _textMuted,
          collapsedIconColor: _textMuted,
          title: Row(
            children: <Widget>[
              const Icon(Icons.shield_moon_outlined, size: 16, color: _amber),
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  my
                      ? 'အော့ဖ်လိုင်း လမ်းညွှန်ချက်'
                      : 'Offline Quick-Action Card',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'ZERO DATA',
                  style: TextStyle(
                    color: _amber,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          children: <Widget>[
            _QuickActionBullet(
              index: '01',
              text: my
                  ? 'အလင်းရောင်ရှိပြီး လူစည်ကားသောနေရာသို့ ရွှေ့ပါ။'
                  : 'Move to a lit, populated area.',
            ),
            const SizedBox(height: 8),
            _QuickActionBullet(
              index: '02',
              text: my
                  ? 'အရေးပေါ်ဆက်သွယ်သူနှင့် ဖုန်းလိုင်းဆက်တိုက်ပြောနေပါ။'
                  : 'Stay on the line with your emergency contact.',
            ),
            const SizedBox(height: 8),
            _QuickActionBullet(
              index: '03',
              text: my
                  ? 'GPS တိမ်းစောင်းပါက အနီးဆုံးထင်ရှားသောနေရာကို ပြောပြပါ။'
                  : 'Share the nearest landmark if GPS drifts.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIncidentHistoryCard() {
    final my = _orchestrator.isMyanmar;
    final incidents = _orchestrator.incidentHistory.take(3).toList();
    return Material(
      color: _surface.withValues(alpha: 0.86),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _border),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _historyExpanded,
          onExpansionChanged: (expanded) =>
              setState(() => _historyExpanded = expanded),
          tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(15, 0, 15, 14),
          iconColor: _textMuted,
          collapsedIconColor: _textMuted,
          leading: const Icon(Icons.history_rounded, color: _ocean, size: 18),
          title: Text(
            my ? 'SOS မှတ်တမ်း' : 'Safety history',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            my
                ? '${incidents.length} ကြိမ် မှတ်တမ်းတင်ထားသည်'
                : '${incidents.length} recent incident${incidents.length == 1 ? '' : 's'}',
            style: const TextStyle(color: _textMuted, fontSize: 10.5),
          ),
          children: incidents.map((incident) {
            final resolved = incident.status == SosIncidentStatus.resolved;
            final color = resolved ? _teal : _amber;
            return Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Row(
                children: <Widget>[
                  Icon(
                    resolved
                        ? Icons.check_circle_outline
                        : Icons.warning_amber_rounded,
                    color: color,
                    size: 17,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '${incident.locationLabel} · ${incident.smsOnly ? 'SMS' : 'Online'}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFD6E4F0),
                        fontSize: 11,
                      ),
                    ),
                  ),
                  Text(
                    resolved ? 'Resolved' : 'Active',
                    style: TextStyle(
                      color: color,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderColor = const Color(0xFF1A3554),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            const Color(0xFF0E223A).withValues(alpha: 0.88),
            const Color(0xFF091627).withValues(alpha: 0.92),
          ],
        ),
        border: Border.all(color: borderColor),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x40020812),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _TelemetryChip extends StatelessWidget {
  const _TelemetryChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _DemoToggleRow extends StatelessWidget {
  const _DemoToggleRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.activeColor,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool value;
  final Color activeColor;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: const TextStyle(color: Color(0xFF8AA5C2), fontSize: 11),
              ),
            ],
          ),
        ),
        Switch(
          value: value,
          activeThumbColor: Colors.white,
          activeTrackColor: activeColor,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _QuickActionBullet extends StatelessWidget {
  const _QuickActionBullet({required this.index, required this.text});

  final String index;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF0E8CD4).withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: const Color(0xFF0E8CD4).withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            index,
            style: const TextStyle(
              color: Color(0xFF7DD3FC),
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFFD6E4F0),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}
