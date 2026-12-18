import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/safety_library_entry.dart';
import 'route_service.dart';

class AssistantRequest {
  const AssistantRequest({
    required this.transcript,
    this.plan,
    this.libraryEntries = const <SafetyLibraryEntry>[],
    this.history = const <Map<String, String>>[],
    this.language = 'en',
    this.sessionId = 'anonymous',
  });
  final String transcript;
  final RoutePlan? plan;
  final List<SafetyLibraryEntry> libraryEntries;
  final List<Map<String, String>> history;
  final String language;
  final String sessionId;
}

class AssistantResponse {
  const AssistantResponse({
    required this.text,
    required this.spokenText,
    required this.citations,
    required this.suggestedAction,
    required this.confidence,
    required this.limitation,
  });
  final String text;
  final String spokenText;
  final List<String> citations;
  final String? suggestedAction;
  final String confidence;
  final String? limitation;

  factory AssistantResponse.fromJson(Map<String, dynamic> json) {
    final text = json['text']?.toString().trim() ?? '';
    if (text.isEmpty) throw const FormatException('Assistant returned no text');
    final rawCitations = json['citations'];
    return AssistantResponse(
      text: text,
      spokenText: json['spokenText']?.toString().trim().isNotEmpty == true
          ? json['spokenText'].toString().trim()
          : text,
      citations: rawCitations is List
          ? rawCitations
                .map((value) => value.toString())
                .toList(growable: false)
          : const <String>[],
      suggestedAction: json['suggestedAction']?.toString(),
      confidence: json['confidence']?.toString() ?? 'limited',
      limitation: json['limitation']?.toString(),
    );
  }
}

class AssistantService {
  AssistantService({required this.endpoint, http.Client? client})
    : _client = client ?? http.Client();
  final Uri endpoint;
  final http.Client _client;

  Future<AssistantResponse> ask(AssistantRequest request) async {
    if (request.transcript.trim().isEmpty) {
      throw const FormatException('Assistant question is empty');
    }
    final response = await _client
        .post(
          endpoint,
          headers: <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{
            'transcript': request.transcript.trim(),
            'language': request.language,
            'sessionId': request.sessionId,
            'history': request.history.take(6).toList(growable: false),
            'routeFacts': request.plan == null
                ? null
                : <String, Object?>{
                    'destination': request.plan!.destination.toJson(),
                    'route': request.plan!.primaryRoute.message,
                    'safePoints': request.plan!.safePoints
                        .map(
                          (point) => <String, Object?>{
                            'name': point.name,
                            'category': point.kind,
                            'location': point.location.toJson(),
                          },
                        )
                        .toList(growable: false),
                    'isFallback': request.plan!.isFallback,
                  },
            'libraryEntries': request.libraryEntries
                .map(
                  (entry) => <String, Object?>{
                    'id': entry.id,
                    'category': entry.category,
                    'title': entry.title(request.language),
                    'body': entry.body(request.language),
                    'jurisdiction': entry.jurisdiction,
                    'sourceName': entry.sourceName,
                    'reviewedAt': entry.reviewedAt.toIso8601String(),
                    'status': entry.status,
                  },
                )
                .toList(growable: false),
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Assistant service returned ${response.statusCode}');
    }
    return AssistantResponse.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }
}

AssistantService? createAssistantService() {
  const endpoint = String.fromEnvironment('SAFEREACH_ASSISTANT_ENDPOINT');
  if (endpoint.trim().isEmpty) return null;
  return AssistantService(endpoint: Uri.parse(endpoint));
}
