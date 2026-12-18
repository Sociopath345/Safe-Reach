import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/auth_service.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.onAuthenticated,
    this.authService,
  });
  final ValueChanged<AuthSession> onAuthenticated;
  final AuthService? authService;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const _bg = Color(0xFF040B16);
  static const _surface = Color(0xFF0B1B2E);
  static const _border = Color(0xFF1A3554);
  static const _ocean = Color(0xFF0E8CD4);
  static const _teal = Color(0xFF0E9F8B);
  static const _muted = Color(0xFF8AA5C2);
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _phoneFocus = FocusNode();
  final _otpFocus = FocusNode();
  Timer? _timer;
  AuthService? _service;
  OtpRequestResult? _challenge;
  int _secondsLeft = 0;
  bool _busy = false;
  String? _error;
  String? _devCode;

  @override
  void initState() {
    super.initState();
    _service = widget.authService ?? createAuthService();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    _phoneFocus.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  bool get _hasChallenge => _challenge != null;

  Future<void> _requestOtp() async {
    final phone = _phoneController.text.trim();
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) {
      setState(
        () =>
            _error = 'Enter a full phone number with country code, e.g. +959…',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = _service == null
          ? const OtpRequestResult(
              challengeId: 'demo',
              expiresInSeconds: 300,
              developmentCode: '123456',
            )
          : await _service!.requestOtp(phone);
      if (!mounted) return;
      _timer?.cancel();
      _challenge = result;
      _devCode = result.developmentCode;
      _secondsLeft = result.expiresInSeconds;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          if (_secondsLeft > 0) _secondsLeft--;
        });
      });
      setState(() => _busy = false);
      _otpFocus.requestFocus();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from SMS.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = _service == null
          ? AuthSession(
              token: 'demo-session',
              phone: _phoneController.text.trim(),
            )
          : await _service!.verifyOtp(
              phone: _phoneController.text.trim(),
              challengeId: _challenge!.challengeId,
              code: code,
            );
      if (!mounted) return;
      widget.onAuthenticated(session);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _enterDemo() {
    widget.onAuthenticated(
      const AuthSession(
        token: 'hackathon-demo-session',
        phone: '+959123456789',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: _bg,
      body: Stack(
        children: <Widget>[
          Positioned(
            top: -130,
            right: -110,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _ocean.withValues(alpha: 0.13),
              ),
            ),
          ),
          Positioned(
            bottom: -160,
            left: -130,
            child: Container(
              width: 330,
              height: 330,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _teal.withValues(alpha: 0.11),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: media.size.height - media.padding.vertical - 50,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 48,
                          height: 48,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _border),
                          ),
                          child: Image.asset(
                            'assets/images/safereach_emblem.png',
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'SAFEREACH',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 34),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _teal.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: _teal.withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: _teal,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'PRIVATE BY DEFAULT',
                            style: TextStyle(
                              color: _teal,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      _hasChallenge
                          ? 'Verify your number'
                          : 'Log in or create your profile',
                      style: const TextStyle(
                        fontSize: 30,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _hasChallenge
                          ? 'We sent a one-time code to ${_phoneController.text}. It expires in ${_secondsLeft}s.'
                          : 'Create your safety profile with your phone number. No password to remember.',
                      style: const TextStyle(
                        color: _muted,
                        height: 1.45,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 26),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: _surface.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: _border),
                      ),
                      child: _hasChallenge
                          ? _buildOtpStep()
                          : _buildPhoneStep(),
                    ),
                    const SizedBox(height: 18),
                    if (_error != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF43F5E)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFF43F5E)
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Color(0xFFFF9BAA),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (_devCode != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5A623)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFF5A623)
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'Development mode: use OTP $_devCode',
                          style: const TextStyle(
                            color: Color(0xFFFFC766),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 34),
                    const Text(
                      'By continuing, you agree to use SafeReach for personal safety support. Emergency actions remain available after sign-in.',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 11,
                        height: 1.4,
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

  Widget _buildPhoneStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: _enterDemo,
          icon: const Icon(Icons.bolt_rounded),
          label: const Text(
            'Enter hackathon demo',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: _teal,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      const Row(
        children: <Widget>[
          Expanded(child: Divider(color: _border)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'SMS OTP INTEGRATION',
              style: TextStyle(
                color: _muted,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          Expanded(child: Divider(color: _border)),
        ],
      ),
      const SizedBox(height: 14),
      const Text(
        'MOBILE NUMBER',
        style: TextStyle(
          color: _muted,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.2,
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _phoneController,
        focusNode: _phoneFocus,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.done,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
        ],
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.phone_rounded),
          hintText: '+95 9 123 456 789',
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        'We’ll send a 6-digit verification code by SMS.',
        style: TextStyle(color: _muted, fontSize: 12),
      ),
      const SizedBox(height: 18),
      _primaryButton(
        label: 'Send secure code',
        icon: Icons.sms_rounded,
        onPressed: _busy ? null : _requestOtp,
      ),
    ],
  );

  Widget _buildOtpStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const Text(
        'VERIFICATION CODE',
        style: TextStyle(
          color: _muted,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.2,
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _otpController,
        focusNode: _otpFocus,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w900,
          letterSpacing: 12,
        ),
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
        ],
        decoration: const InputDecoration(
          counterText: '',
          hintText: '••••••',
          hintStyle: TextStyle(letterSpacing: 12, color: _border),
        ),
      ),
      const SizedBox(height: 18),
      _primaryButton(
        label: 'Enter SafeReach',
        icon: Icons.arrow_forward_rounded,
        onPressed: _busy ? null : _verifyOtp,
      ),
      const SizedBox(height: 8),
      Row(
        children: <Widget>[
          Expanded(
            child: OutlinedButton(
              onPressed: _busy
                  ? null
                  : () {
                      setState(() {
                        _challenge = null;
                        _devCode = null;
                        _otpController.clear();
                      });
                    },
              child: const Text('Change number'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: _secondsLeft == 0 && !_busy ? _requestOtp : null,
              child: Text(
                _secondsLeft == 0
                    ? 'Resend code'
                    : 'Resend in ${_secondsLeft}s',
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _primaryButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      style: FilledButton.styleFrom(
        backgroundColor: _ocean,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}
