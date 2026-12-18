import 'package:flutter_test/flutter_test.dart';

import 'package:safereach/services/assistant_service.dart';

void main() {
  test('parses grounded response with citations and spoken text', () {
    final response = AssistantResponse.fromJson(<String, dynamic>{
      'text': 'Use the verified point shown on the route.',
      'spokenText': 'Use the verified point shown on your route.',
      'citations': <String>['route.safePoints'],
      'suggestedAction': 'open_safe_point',
      'confidence': 'high',
      'limitation': null,
    });

    expect(response.text, contains('verified point'));
    expect(response.spokenText, isNotEmpty);
    expect(response.citations, contains('route.safePoints'));
    expect(response.confidence, 'high');
  });

  test('rejects an empty assistant response', () {
    expect(
      () => AssistantResponse.fromJson(<String, dynamic>{'text': ' '}),
      throwsFormatException,
    );
  });
}
