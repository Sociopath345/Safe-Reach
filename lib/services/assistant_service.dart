import 'dart:convert';

import 'package:http/http.dart' as http;

import 'route_service.dart';

class AssistantService {
  AssistantService({required this.endpoint, http.Client? client})
    : _client = client ?? http.Client();

  final Uri endpoint;
  final http.Client _client;

  Future<String> ask({required String transcript, RoutePlan? plan}) async {
    final response = await _client
        .post(
          endpoint,
          headers: <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{
            'messages': <Map<String, String>>[
              <String, String>{
                'role': 'system',
                'content': 'You are SafeReach JARVIS. Give concise safety guidance. Never claim a place or route is safe with certainty. Use only the route facts supplied by the app. If danger is reported, recommend SOS or the nearest verified safe point.',
              },
              <String, String>{'role': 'user', 'content': transcript},
            ],
            'route': plan == null
                ? null
                : <String, Object?>{
                    'destination': plan.destination.toJson(),
                    'route': plan.primaryRoute.message,
                    'safePoints': plan.safePoints
                        .map((point) => point.name)
                        .toList(),
                  },
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Assistant service returned ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final answer = decoded['response']?.toString().trim();
    if (answer == null || answer.isEmpty) {
      throw const FormatException('Assistant returned no response');
    }
    return answer;
  }
}

AssistantService? createAssistantService() {
  const endpoint = String.fromEnvironment('SAFEREACH_ASSISTANT_ENDPOINT');
  if (endpoint.trim().isEmpty) return null;
  return AssistantService(endpoint: Uri.parse(endpoint));
}
