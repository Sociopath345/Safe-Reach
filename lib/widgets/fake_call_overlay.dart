import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/sos_service.dart';

enum FakeCallerPreset {
  dad,
  brother,
  friend;

  String get displayName {
    switch (this) {
      case FakeCallerPreset.dad:
        return 'Dad';
      case FakeCallerPreset.brother:
        return 'Brother';
      case FakeCallerPreset.friend:
        return 'Friend';
    }
  }

  String get initial => displayName[0];

  List<String> get scriptLines {
    switch (this) {
      case FakeCallerPreset.dad:
        return const <String>[
          "Hey, I'm right outside the corner waiting for you, where are you?",
          "Okay good, I see the street light ahead. Keep walking straight toward the main road.",
          "Stay on the phone with me until you reach the car, I'm right here.",
        ];
      case FakeCallerPreset.brother:
        return const <String>[
          "Hey! I just pulled up near the entrance, are you almost out?",
          "Yeah I've got the hazard lights on. Walk toward the bright shop on your right.",
          "Don't hang up, I'm watching the corner right now, see you in thirty seconds.",
        ];
      case FakeCallerPreset.friend:
        return const <String>[
          "Hey, I'm right outside the corner waiting for you, where are you?",
          "Awesome, I'm standing by the main junction with the others. Head straight this way.",
          "Stay on the line with me, we're literally two minutes apart.",
        ];
    }
  }
}

/// Realistic dark full-screen Incoming / Active Fake Call escape overlay.
/// Works 100% offline using native Android TextToSpeech via [PlatformSosService]
/// with live spoken-line captions on all platforms including Flutter Web.
class FakeCallOverlay extends StatefulWidget {
  const FakeCallOverlay({
    super.key,
    required this.caller,
    required this.sosService,
    required this.onDismiss,
  });

  final FakeCallerPreset caller;
  final PlatformSosService sosService;
  final VoidCallback onDismiss;

  @override
  State<FakeCallOverlay> createState() => _FakeCallOverlayState();
}

class _FakeCallOverlayState extends State<FakeCallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ringController;
  Timer? _callTimer;
  Timer? _scriptTimer;
  Timer? _ringHapticTimer;

  bool _answered = false;
  bool _muted = false;
  bool _speakerOn = true;
  int _elapsedSeconds = 0;
  int _scriptIndex = 0;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    HapticFeedback.heavyImpact();
    _ringHapticTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_answered && mounted) {
        HapticFeedback.mediumImpact();
      }
    });
  }

  @override
  void dispose() {
    _ringHapticTimer?.cancel();
    _callTimer?.cancel();
    _scriptTimer?.cancel();
    _ringController.dispose();
    widget.sosService.stopSpeaking();
    super.dispose();
  }

  void _answerCall() {
    _ringHapticTimer?.cancel();
    HapticFeedback.lightImpact();
    setState(() {
      _answered = true;
      _elapsedSeconds = 0;
      _scriptIndex = 0;
    });

    _speakCurrentLine();

    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsedSeconds++);
    });

    _scriptTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_answered) return;
      final lines = widget.caller.scriptLines;
      if (_scriptIndex < lines.length - 1) {
        setState(() => _scriptIndex++);
        _speakCurrentLine();
      }
    });
  }

  void _speakCurrentLine() {
    if (_muted) return;
    final line = widget.caller.scriptLines[_scriptIndex];
    widget.sosService.speakOffline(line);
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    if (_muted) {
      widget.sosService.stopSpeaking();
    } else {
      _speakCurrentLine();
    }
  }

  void _endCall() {
    _ringHapticTimer?.cancel();
    _callTimer?.cancel();
    _scriptTimer?.cancel();
    widget.sosService.stopSpeaking();
    widget.onDismiss();
  }

  String _formattedDuration() {
    final mins = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final activeLine = widget.caller.scriptLines[_scriptIndex];

    return Material(
      color: const Color(0xFF040911),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0xFF0A1B2E),
              Color(0xFF050C17),
              Color(0xFF02050A),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 28,
                ),
                child: Column(
                  children: <Widget>[
                    const SizedBox(height: 16),
                    Text(
                      _answered ? _formattedDuration() : 'Mobile • Incoming call',
                      style: TextStyle(
                        color: _answered
                            ? const Color(0xFF5EEAD4)
                            : const Color(0xFF94A3B8),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.caller.displayName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 32),
                    // Pulsing caller avatar
                    AnimatedBuilder(
                      animation: _ringController,
                      builder: (BuildContext context, Widget? child) {
                        final glow = _answered
                            ? 0.22
                            : 0.16 + _ringController.value * 0.28;
                        return Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF0E2540),
                            border: Border.all(
                              color: (_answered
                                      ? const Color(0xFF0E9F8B)
                                      : const Color(0xFF0E8CD4))
                                  .withValues(alpha: 0.7),
                              width: 2.5,
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: (_answered
                                        ? const Color(0xFF0E9F8B)
                                        : const Color(0xFF0E8CD4))
                                    .withValues(alpha: glow),
                                blurRadius: 34,
                                spreadRadius: _answered ? 4 : 10,
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              widget.caller.initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 42,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 28),
                    if (_answered)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0B1B2E).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFF1A3554),
                          ),
                        ),
                        child: Column(
                          children: <Widget>[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Icon(
                                  _muted
                                      ? Icons.volume_off_rounded
                                      : Icons.graphic_eq_rounded,
                                  size: 16,
                                  color: _muted
                                      ? const Color(0xFFF5A623)
                                      : const Color(0xFF5EEAD4),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _muted
                                      ? 'VOICE MUTED'
                                      : 'OFFLINE VOICE ACTIVE',
                                  style: TextStyle(
                                    color: _muted
                                        ? const Color(0xFFF5A623)
                                        : const Color(0xFF5EEAD4),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '"$activeLine"',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontSize: 13,
                                fontStyle: FontStyle.italic,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const Spacer(),
                    if (!_answered)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          _CallActionCircle(
                            icon: Icons.call_end_rounded,
                            label: 'Decline',
                            color: const Color(0xFFE11D48),
                            onTap: _endCall,
                          ),
                          _CallActionCircle(
                            icon: Icons.call_rounded,
                            label: 'Answer',
                            color: const Color(0xFF0E9F8B),
                            onTap: _answerCall,
                          ),
                        ],
                      )
                    else ...<Widget>[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          _CallActionCircle(
                            icon: _muted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                            label: _muted ? 'Unmute' : 'Mute',
                            color: _muted
                                ? const Color(0xFFF5A623)
                                : const Color(0xFF1A3554),
                            size: 58,
                            onTap: _toggleMute,
                          ),
                          _CallActionCircle(
                            icon: _speakerOn
                                ? Icons.volume_up_rounded
                                : Icons.volume_down_rounded,
                            label: 'Speaker',
                            color: _speakerOn
                                ? const Color(0xFF0E8CD4)
                                : const Color(0xFF1A3554),
                            size: 58,
                            onTap: () =>
                                setState(() => _speakerOn = !_speakerOn),
                          ),
                        ],
                      ),
                      const SizedBox(height: 26),
                      _CallActionCircle(
                        icon: Icons.call_end_rounded,
                        label: 'End',
                        color: const Color(0xFFE11D48),
                        onTap: _endCall,
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CallActionCircle extends StatelessWidget {
  const _CallActionCircle({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.size = 68,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Material(
            color: color,
            shape: const CircleBorder(),
            elevation: 8,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, color: Colors.white, size: size * 0.44),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
