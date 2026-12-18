import 'package:flutter_test/flutter_test.dart';

import 'package:safereach/models/safety_library_entry.dart';
import 'package:safereach/services/safety_library_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('parses bilingual entry and preserves source metadata', () {
    final entry = SafetyLibraryEntry.fromJson(<String, dynamic>{
      'id': 'test-right',
      'category': 'rights',
      'titleEn': 'Ask for help',
      'titleMy': 'အကူအညီတောင်းပါ',
      'summaryEn': 'Summary',
      'summaryMy': 'အကျဉ်းချုပ်',
      'bodyEn': 'Body',
      'bodyMy': 'အကြောင်းအရာ',
      'jurisdiction': 'General',
      'sourceName': 'Source',
      'sourceUrl': 'https://example.com',
      'effectiveDate': '2026-12-18',
      'reviewedAt': '2026-12-18',
      'status': 'educational',
      'tags': <String>['help'],
    });

    expect(entry.title('my'), 'အကူအညီတောင်းပါ');
    expect(entry.sourceUrl, 'https://example.com');
    expect(entry.status, 'educational');
  });

  test('rejects an unsupported status and missing source', () {
    expect(
      () => SafetyLibraryEntry.fromJson(<String, dynamic>{'id': 'bad'}),
      throwsFormatException,
    );
    final json = <String, dynamic>{
      'id': 'bad-status',
      'category': 'laws',
      'titleEn': 'x',
      'titleMy': 'x',
      'summaryEn': 'x',
      'summaryMy': 'x',
      'bodyEn': 'x',
      'bodyMy': 'x',
      'jurisdiction': 'x',
      'sourceName': 'x',
      'sourceUrl': 'x',
      'effectiveDate': '2026-12-18',
      'reviewedAt': '2026-12-18',
      'status': 'guess',
      'tags': <String>[],
    };
    expect(() => SafetyLibraryEntry.fromJson(json), throwsFormatException);
  });

  test('loads bundled content and searches by category and tag', () async {
    final service = SafetyLibraryService();
    final results = await service.search('SOS', category: 'precautions');
    expect(results, isNotEmpty);
    expect(results.every((entry) => entry.category == 'precautions'), isTrue);
  });
}
