import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:safereach/services/auth_service.dart';

void main() {
  test('parses an OTP challenge and development delivery code', () async {
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode(<String, Object>{
          'challengeId': 'challenge-1',
          'expiresInSeconds': 300,
          'developmentCode': '123456',
        }),
        200,
      ),
    );
    final result = await AuthService(
      endpoint: Uri.parse('https://example.test'),
      client: client,
    ).requestOtp('+959123456789');
    expect(result.challengeId, 'challenge-1');
    expect(result.developmentCode, '123456');
  });

  test('parses a verified session', () async {
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode(<String, String>{
          'token': 'session-token',
          'phone': '+959123456789',
        }),
        200,
      ),
    );
    final result =
        await AuthService(
          endpoint: Uri.parse('https://example.test'),
          client: client,
        ).verifyOtp(
          phone: '+959123456789',
          challengeId: 'challenge-1',
          code: '123456',
        );
    expect(result.token, 'session-token');
    expect(result.phone, '+959123456789');
  });
}
