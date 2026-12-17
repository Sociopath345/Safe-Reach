import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'services/orchestrator.dart';
import 'services/sos_service.dart';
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
  runApp(const SafeReachApp());
}

class SafeReachApp extends StatelessWidget {
  const SafeReachApp({super.key, this.orchestrator});

  final SosOrchestrator? orchestrator;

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
      home: SafeReachHomeScreen(orchestrator: orchestrator),
    );
  }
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
    _orchestrator.removeListener(_onStateChanged);
    if (_ownsOrchestrator) {
      _orchestrator.dispose();
    }
    super.dispose();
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
            return Padding(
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
                              'Override network, GPS & contact for live demos',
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
                  const SizedBox(height: 20),
                  _GlassPanel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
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
                        const Divider(color: _border, height: 22),
                        _DemoToggleRow(
                          icon: Icons.my_location_rounded,
                          iconColor: _teal,
                          title: 'Use Demo Coords',
                          subtitle: 'Instant fix (1.3521, 103.8198)',
                          value: _orchestrator.useDemoCoords,
                          activeColor: _teal,
                          onChanged: (bool val) {
                            _orchestrator.setUseDemoCoords(val);
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'EMERGENCY CONTACT NUMBER',
                    style: TextStyle(
                      color: _textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: phoneController,
                          keyboardType: TextInputType.phone,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: '+65 9123 4567',
                            hintStyle: const TextStyle(
                              color: Color(0xFF4F6D8F),
                            ),
                            prefixIcon: const Icon(
                              Icons.phone_outlined,
                              size: 18,
                              color: _textMuted,
                            ),
                            filled: true,
                            fillColor: _bgDeep,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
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
                          ),
                          onSubmitted: (String value) {
                            _orchestrator.setEmergencyPhone(value);
                            Navigator.of(sheetContext).pop();
                          },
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
                          _orchestrator.setEmergencyPhone(phoneController.text);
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
    ).whenComplete(phoneController.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final isAlert = _orchestrator.isActive;
    final isEscalated = _orchestrator.isEscalated;

    return Scaffold(
      backgroundColor: _bgDeep,
      body: Stack(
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
                          (isEscalated ? _crimson : _teal)
                              .withValues(alpha: isEscalated ? 0.22 : 0.16),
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
                        builder: (
                          BuildContext context,
                          BoxConstraints constraints,
                        ) {
                          return SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: constraints.maxHeight - 24,
                              ),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  _buildContactCapsule(),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    child: AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 300),
                                      switchInCurve: Curves.easeOutCubic,
                                      switchOutCurve: Curves.easeInCubic,
                                      child: _orchestrator.isActive
                                          ? _buildActiveSosView()
                                          : _buildIdleView(),
                                    ),
                                  ),
                                  _buildQuickActionCard(),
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
        ],
      ),
    );
  }

  Widget _buildTopHeader() {
    final isOffline = _orchestrator.simulateNoData;
    final statusColor = isOffline ? _amber : _teal;
    final statusLabel = isOffline ? 'SMS ONLY' : 'ONLINE';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
      child: Row(
        children: <Widget>[
          // Luminous emblem badge
          Container(
            width: 38,
            height: 38,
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
          const SizedBox(width: 11),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'SAFEREACH',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  height: 1.05,
                ),
              ),
              SizedBox(height: 1),
              Text(
                'ဘေးကင်းလက်လှမ်း',
                style: TextStyle(
                  color: Color(0xFF7FB8D8),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const Spacer(),
          // Live status telemetry pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: statusColor.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 7,
                  height: 7,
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
                const SizedBox(width: 6),
                Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Demo Controls button
          IconButton(
            tooltip: 'Demo Controls',
            onPressed: _openDemoControlsSheet,
            style: IconButton.styleFrom(
              backgroundColor: _surface.withValues(alpha: 0.9),
              foregroundColor: const Color(0xFFCBD5E1),
              side: const BorderSide(color: _border),
              minimumSize: const Size(38, 38),
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.tune_rounded, size: 18),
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
                      _orchestrator.emergencyPhone,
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
    return Column(
      key: const ValueKey<String>('idle_view'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        HoldSosButton(
          isDispatching: _orchestrator.isDispatching,
          onTriggered: _orchestrator.triggerSos,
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
                  ? 'DEMO GPS READY'
                  : 'GPS + FALLBACK',
              color: _teal,
            ),
            _TelemetryChip(
              icon: Icons.sms_outlined,
              label: _orchestrator.simulateNoData
                  ? 'OFFLINE CELLULAR SMS'
                  : 'DIRECT SMS CHANNEL',
              color: _orchestrator.simulateNoData ? _amber : _ocean,
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Press & hold 1.5s to transmit location SMS,\nthen unlock immediate one-tap voice call.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _textMuted,
            fontSize: 12,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildActiveSosView() {
    final smsStatus = _orchestrator.lastSmsStatus ?? SmsStatus.error;
    final smsOk = smsStatus.isSuccess;
    final isEscalated = _orchestrator.isEscalated;
    final bannerColor = smsOk ? _teal : _crimson;
    final bannerTitle = smsOk
        ? (_orchestrator.simulateNoData ? 'SMS SENT · OFFLINE' : 'SMS SENT')
        : 'SMS FAILED — TAP TO CALL';
    final bannerSubtitle = smsOk
        ? 'Delivered to ${_orchestrator.emergencyPhone} via SmsManager'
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
                color: (highlightCall ? _crimson : _ocean)
                    .withValues(alpha: highlightCall ? 0.5 : 0.35),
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
                          isEscalated ? 'ESCALATED — CALL NOW' : 'CALL NOW',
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
                      color: (isEscalated ? _amber : _ocean)
                          .withValues(alpha: 0.14),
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
                final isLast = entry.key == _orchestrator.decisionLog.length - 1;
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
        HoldSafeButton(onConfirmed: _handleSafeCancel),
      ],
    );
  }

  Widget _buildQuickActionCard() {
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
              const Icon(
                Icons.shield_moon_outlined,
                size: 16,
                color: _amber,
              ),
              const SizedBox(width: 9),
              const Flexible(
                child: Text(
                  'Offline Quick-Action Card',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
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
          children: const <Widget>[
            _QuickActionBullet(
              index: '01',
              text: 'Move to a lit, populated area.',
            ),
            SizedBox(height: 8),
            _QuickActionBullet(
              index: '02',
              text: 'Stay on the line with your emergency contact.',
            ),
            SizedBox(height: 8),
            _QuickActionBullet(
              index: '03',
              text: 'Share the nearest landmark if GPS drifts.',
            ),
          ],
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
                style: const TextStyle(
                  color: Color(0xFF8AA5C2),
                  fontSize: 11,
                ),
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
  const _QuickActionBullet({
    required this.index,
    required this.text,
  });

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
