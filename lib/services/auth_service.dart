import 'dart:convert';

import 'package:http/http.dart' as http;

class OtpRequestResult {
  const OtpRequestResult({
    required this.challengeId,
    required this.expiresInSeconds,
    this.developmentCode,
  });
  final String challengeId;
  final int expiresInSeconds;
  final String? developmentCode;

  factory OtpRequestResult.fromJson(Map<String, dynamic> json) {
    final challengeId = json['challengeId']?.toString();
    if (challengeId == null || challengeId.isEmpty) {
      throw const FormatException('OTP response has no challenge ID');
    }
    return OtpRequestResult(
      challengeId: challengeId,
      expiresInSeconds: (json['expiresInSeconds'] as num?)?.toInt() ?? 300,
      developmentCode: json['developmentCode']?.toString(),
    );
  }
}

class AuthSession {
  const AuthSession({required this.token, required this.phone});
  final String token;
  final String phone;
}

class AuthService {
  AuthService({required this.endpoint, http.Client? client})
    : _client = client ?? http.Client();
  final Uri endpoint;
  final http.Client _client;

  Future<OtpRequestResult> requestOtp(String phone) async {
    final response = await _client
        .post(
          endpoint.resolve('/auth/request-otp'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, String>{'phone': phone}),
        )
        .timeout(const Duration(seconds: 10));
    return _parse(response, OtpRequestResult.fromJson);
  }

  Future<AuthSession> verifyOtp({
    required String phone,
    required String challengeId,
    required String code,
  }) async {
    final response = await _client
        .post(
          endpoint.resolve('/auth/verify-otp'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, String>{
            'phone': phone,
            'challengeId': challengeId,
            'code': code,
          }),
        )
        .timeout(const Duration(seconds: 10));
    return _parse(
      response,
      (json) => AuthSession(
        token: json['token']?.toString() ?? '',
        phone: json['phone']?.toString() ?? phone,
      ),
    );
  }

  T _parse<T>(http.Response response, T Function(Map<String, dynamic>) decode) {
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        json['error']?.toString() ?? 'Authentication request failed',
      );
    }
    return decode(json);
  }
}

AuthService? createAuthService() {
  const endpoint = String.fromEnvironment('SAFEREACH_AUTH_ENDPOINT');
  if (endpoint.trim().isEmpty) return null;
  return AuthService(endpoint: Uri.parse(endpoint));
}
