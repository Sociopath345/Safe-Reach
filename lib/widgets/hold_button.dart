import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Award-grade central 1.5s Hold-to-SOS beacon orb with precision radar
/// reticle, breathing idle ripples, luminous sweep-gradient charge ring,
/// and staged haptic feedback.
class HoldSosButton extends StatefulWidget {
  const HoldSosButton({
    super.key,
    required this.onTriggered,
    this.holdDuration = const Duration(milliseconds: 1500),
    this.isDispatching = false,
    this.idleLabel = 'HOLD SOS',
    this.holdingLabel = 'CHARGING',
    this.subLabel = '1.5s HOLD',
    this.dispatchingLabel = 'DISPATCHING',
  });

  final VoidCallback onTriggered;
  final Duration holdDuration;
  final bool isDispatching;
  final String idleLabel;
  final String holdingLabel;
  final String subLabel;
  final String dispatchingLabel;

  @override
  State<HoldSosButton> createState() => _HoldSosButtonState();
}

class _HoldSosButtonState extends State<HoldSosButton>
    with TickerProviderStateMixin {
  late final AnimationController _holdController;
  late final AnimationController _rippleController;
  Timer? _hapticTimer;
  bool _isHolding = false;
  bool _hasTriggered = false;

  @override
  void initState() {
    super.initState();
    _holdController = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    )..addStatusListener(_onHoldStatusChanged);

    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _hapticTimer?.cancel();
    _holdController.removeStatusListener(_onHoldStatusChanged);
    _holdController.dispose();
    _rippleController.dispose();
    super.dispose();
  }

  void _onHoldStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_hasTriggered) {
      _hasTriggered = true;
      _hapticTimer?.cancel();
      _isHolding = false;
      HapticFeedback.heavyImpact();
      HapticFeedback.vibrate();
      widget.onTriggered();
      _holdController.reset();
      if (mounted) setState(() {});
    }
  }

  void _startHold() {
    if (widget.isDispatching) return;
    _hasTriggered = false;
    setState(() => _isHolding = true);
    HapticFeedback.lightImpact();

    _hapticTimer?.cancel();
    _hapticTimer = Timer.periodic(const Duration(milliseconds: 280), (_) {
      if (_isHolding && !_hasTriggered) {
        HapticFeedback.selectionClick();
      }
    });

    _holdController.forward(from: 0);
  }

  void _cancelHold() {
    _hapticTimer?.cancel();
    if (!_isHolding) return;
    setState(() => _isHolding = false);
    if (!_hasTriggered) {
      _holdController.animateBack(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const double canvasSize = 264;
    const double ringSize = 216;
    const double orbSize = 176;

    return Listener(
      onPointerDown: (_) => _startHold(),
      onPointerUp: (_) => _cancelHold(),
      onPointerCancel: (_) => _cancelHold(),
      child: Semantics(
        button: true,
        label: 'Hold for 1.5 seconds to send emergency SOS',
        child: SizedBox(
          width: canvasSize,
          height: canvasSize,
          child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              _holdController,
              _rippleController,
            ]),
            builder: (BuildContext context, Widget? child) {
              final progress = _holdController.value;
              final ripple = _rippleController.value;
              final scale = _isHolding ? 0.94 : 1.0;

              return Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  // Precision tactical reticle + subtle breathing radar waves
                  CustomPaint(
                    size: const Size(canvasSize, canvasSize),
                    painter: _TacticalReticlePainter(
                      ripple: ripple,
                      isHolding: _isHolding,
                      holdProgress: progress,
                    ),
                  ),
                  // Luminous progress ring
                  CustomPaint(
                    size: const Size(ringSize, ringSize),
                    painter: _LuminousRingPainter(
                      progress: progress,
                      isHolding: _isHolding,
                    ),
                  ),
                  // Central sculptural SOS orb
                  AnimatedScale(
                    scale: scale,
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOutCubic,
                    child: Container(
                      width: orbSize,
                      height: orbSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(-0.28, -0.35),
                          radius: 0.95,
                          colors: _isHolding
                              ? const <Color>[
                                  Color(0xFFFF6B86),
                                  Color(0xFFE11D48),
                                  Color(0xFF881337),
                                ]
                              : const <Color>[
                                  Color(0xFFF43F5E),
                                  Color(0xFFBE123C),
                                  Color(0xFF700D2B),
                                ],
                        ),
                        border: Border.all(
                          color: _isHolding
                              ? const Color(0xCCFFE4E6)
                              : const Color(0x66FDA4AF),
                          width: _isHolding ? 2.5 : 1.8,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Color.fromRGBO(
                              225,
                              29,
                              72,
                              _isHolding ? 0.62 : 0.34,
                            ),
                            blurRadius: _isHolding ? 40 : 28,
                            spreadRadius: _isHolding ? 6 : 2,
                          ),
                          const BoxShadow(
                            color: Color(0x80040A14),
                            blurRadius: 18,
                            offset: Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          // Subtle top glass specular highlight
                          Positioned(
                            top: 10,
                            child: Container(
                              width: 96,
                              height: 36,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: <Color>[
                                    Colors.white.withValues(alpha: 0.24),
                                    Colors.white.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              if (widget.isDispatching) ...<Widget>[
                                const SizedBox(
                                  width: 30,
                                  height: 30,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.8,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  widget.dispatchingLabel,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                              ] else ...<Widget>[
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.14),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.25),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.sensors_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _isHolding
                                      ? widget.holdingLabel
                                      : widget.idleLabel,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    _isHolding
                                        ? '${((1 - progress) * 1.5).clamp(0.0, 1.5).toStringAsFixed(1)}s'
                                        : widget.subLabel,
                                    style: const TextStyle(
                                      color: Color(0xFFFFE4E6),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TacticalReticlePainter extends CustomPainter {
  const _TacticalReticlePainter({
    required this.ripple,
    required this.isHolding,
    required this.holdProgress,
  });

  final double ripple;
  final bool isHolding;
  final double holdProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;

    // Subtle concentric telemetry rings
    final ringPaint = Paint()
      ..color = const Color(0xFF0E8CD4).withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, maxR - 4, ringPaint);
    canvas.drawCircle(center, maxR - 20, ringPaint);

    // Precision compass ticks around outer ring
    final tickPaint = Paint()
      ..color = Colors.white.withValues(alpha: isHolding ? 0.22 : 0.1)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 24; i++) {
      final angle = (i * 2 * math.pi) / 24;
      final isMajor = i % 6 == 0;
      final inner = maxR - (isMajor ? 10 : 6);
      final outer = maxR - 2;
      canvas.drawLine(
        Offset(center.dx + inner * math.cos(angle),
            center.dy + inner * math.sin(angle)),
        Offset(center.dx + outer * math.cos(angle),
            center.dy + outer * math.sin(angle)),
        tickPaint,
      );
    }

    // Two staggered breathing radar waves
    for (final offset in const <double>[0.0, 0.5]) {
      final phase = (ripple + offset) % 1.0;
      final radius = 88 + phase * (maxR - 90);
      final opacity = (1.0 - phase) * (isHolding ? 0.34 : 0.18);
      final wavePaint = Paint()
        ..color = const Color(0xFFF43F5E).withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(center, radius, wavePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TacticalReticlePainter oldDelegate) {
    return oldDelegate.ripple != ripple ||
        oldDelegate.isHolding != isHolding ||
        oldDelegate.holdProgress != holdProgress;
  }
}

class _LuminousRingPainter extends CustomPainter {
  const _LuminousRingPainter({
    required this.progress,
    required this.isHolding,
  });

  final double progress;
  final bool isHolding;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 6.5;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = const Color(0xFF1A3554).withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);

    // Outer bloom glow
    final glowPaint = Paint()
      ..color = const Color(0xFFF43F5E).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 5
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, glowPaint);

    // Crisp luminous progress arc
    final arcPaint = Paint()
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: <Color>[
          Color(0xFFF43F5E),
          Color(0xFFFB7185),
          Color(0xFFF5A623),
        ],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _LuminousRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isHolding != isHolding;
  }
}

/// Full-width 1.5s Hold-to-Cancel ("I'm Safe") glass capsule with smooth
/// luminous teal fill bar and haptic confirmation.
class HoldSafeButton extends StatefulWidget {
  const HoldSafeButton({
    super.key,
    required this.onConfirmed,
    this.holdDuration = const Duration(milliseconds: 1500),
    this.idleLabel = "Hold 1.5s — I'm Safe (Send SMS)",
    this.holdingLabel = 'Keep holding to confirm safe...',
  });

  final VoidCallback onConfirmed;
  final Duration holdDuration;
  final String idleLabel;
  final String holdingLabel;

  @override
  State<HoldSafeButton> createState() => _HoldSafeButtonState();
}

class _HoldSafeButtonState extends State<HoldSafeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _hapticTimer;
  bool _isHolding = false;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    )..addStatusListener(_onStatusChanged);
  }

  @override
  void dispose() {
    _hapticTimer?.cancel();
    _controller.removeStatusListener(_onStatusChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_confirmed) {
      _confirmed = true;
      _hapticTimer?.cancel();
      _isHolding = false;
      HapticFeedback.mediumImpact();
      widget.onConfirmed();
      _controller.reset();
      if (mounted) setState(() {});
    }
  }

  void _startHold() {
    _confirmed = false;
    setState(() => _isHolding = true);
    HapticFeedback.selectionClick();
    _hapticTimer?.cancel();
    _hapticTimer = Timer.periodic(const Duration(milliseconds: 320), (_) {
      if (_isHolding && !_confirmed) {
        HapticFeedback.selectionClick();
      }
    });
    _controller.forward(from: 0);
  }

  void _cancelHold() {
    _hapticTimer?.cancel();
    if (!_isHolding) return;
    setState(() => _isHolding = false);
    if (!_confirmed) {
      _controller.animateBack(
        0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _startHold(),
      onPointerUp: (_) => _cancelHold(),
      onPointerCancel: (_) => _cancelHold(),
      child: Semantics(
        button: true,
        label: "Hold 1.5 seconds to cancel alert and send I'm Safe SMS",
        child: AnimatedBuilder(
          animation: _controller,
          builder: (BuildContext context, Widget? child) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 54,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF0A1B2E),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _isHolding
                        ? const Color(0xFF14B8A6)
                        : const Color(0xFF1E3A5A),
                    width: _isHolding ? 1.5 : 1,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _controller.value.clamp(0.0, 1.0),
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: <Color>[
                              Color(0x550E9F8B),
                              Color(0x8814B8A6),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF0E9F8B)
                                  .withValues(alpha: 0.2),
                            ),
                            child: const Icon(
                              Icons.verified_user_rounded,
                              size: 15,
                              color: Color(0xFF5EEAD4),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _isHolding
                                ? widget.holdingLabel
                                : widget.idleLabel,
                            style: const TextStyle(
                              color: Color(0xFF99F6E4),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
