class SafetyLibraryEntry {
  const SafetyLibraryEntry({
    required this.id,
    required this.category,
    required this.titleEn,
    required this.titleMy,
    required this.summaryEn,
    required this.summaryMy,
    required this.bodyEn,
    required this.bodyMy,
    required this.jurisdiction,
    required this.sourceName,
    required this.sourceUrl,
    required this.effectiveDate,
    required this.reviewedAt,
    required this.status,
    required this.tags,
    this.videoId,
  });

  final String id;
  final String category;
  final String titleEn;
  final String titleMy;
  final String summaryEn;
  final String summaryMy;
  final String bodyEn;
  final String bodyMy;
  final String jurisdiction;
  final String sourceName;
  final String sourceUrl;
  final DateTime effectiveDate;
  final DateTime reviewedAt;
  final String status;
  final List<String> tags;
  final String? videoId;

  factory SafetyLibraryEntry.fromJson(Map<String, dynamic> json) {
    final requiredText = <String>[
      'id',
      'category',
      'titleEn',
      'titleMy',
      'summaryEn',
      'summaryMy',
      'bodyEn',
      'bodyMy',
      'jurisdiction',
      'sourceName',
      'sourceUrl',
      'status',
    ];
    for (final key in requiredText) {
      if (json[key] is! String || (json[key] as String).trim().isEmpty) {
        throw FormatException('Library entry is missing $key');
      }
    }
    final status = json['status'] as String;
    if (!const <String>{
      'educational',
      'verified',
      'needs-review',
    }.contains(status)) {
      throw FormatException('Unsupported library status: $status');
    }
    final tags = json['tags'];
    if (tags is! List || tags.any((tag) => tag is! String)) {
      throw const FormatException('Library tags must be a list of strings');
    }
    DateTime parseDate(String key) {
      final value = DateTime.tryParse(json[key]?.toString() ?? '');
      if (value == null) throw FormatException('Invalid library date: $key');
      return value;
    }

    return SafetyLibraryEntry(
      id: json['id'] as String,
      category: json['category'] as String,
      titleEn: json['titleEn'] as String,
      titleMy: json['titleMy'] as String,
      summaryEn: json['summaryEn'] as String,
      summaryMy: json['summaryMy'] as String,
      bodyEn: json['bodyEn'] as String,
      bodyMy: json['bodyMy'] as String,
      jurisdiction: json['jurisdiction'] as String,
      sourceName: json['sourceName'] as String,
      sourceUrl: json['sourceUrl'] as String,
      effectiveDate: parseDate('effectiveDate'),
      reviewedAt: parseDate('reviewedAt'),
      status: status,
      tags: List<String>.unmodifiable(tags.cast<String>()),
      videoId: json['videoId']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'category': category,
    'titleEn': titleEn,
    'titleMy': titleMy,
    'summaryEn': summaryEn,
    'summaryMy': summaryMy,
    'bodyEn': bodyEn,
    'bodyMy': bodyMy,
    'jurisdiction': jurisdiction,
    'sourceName': sourceName,
    'sourceUrl': sourceUrl,
    'effectiveDate': effectiveDate.toIso8601String().split('T').first,
    'reviewedAt': reviewedAt.toIso8601String().split('T').first,
    'status': status,
    'tags': tags,
    if (videoId != null) 'videoId': videoId,
  };

  String title(String language) => language == 'my' ? titleMy : titleEn;
  String summary(String language) => language == 'my' ? summaryMy : summaryEn;
  String body(String language) => language == 'my' ? bodyMy : bodyEn;
}
