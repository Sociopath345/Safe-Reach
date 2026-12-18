import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/safety_library_entry.dart';

class SafetyLibraryService {
  SafetyLibraryService({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  List<SafetyLibraryEntry>? _entries;

  Future<void> load() async {
    if (_entries != null) return;
    final decoded = jsonDecode(
      await _bundle.loadString('assets/content/safety_library.json'),
    );
    if (decoded is! List) throw const FormatException('Library must be a list');
    final entries = decoded
        .map(
          (item) => SafetyLibraryEntry.fromJson(item as Map<String, dynamic>),
        )
        .toList(growable: false);
    final ids = <String>{};
    for (final entry in entries) {
      if (!ids.add(entry.id)) {
        throw FormatException('Duplicate library ID: ${entry.id}');
      }
    }
    _entries = entries;
  }

  Future<List<SafetyLibraryEntry>> all() async {
    await load();
    return List<SafetyLibraryEntry>.unmodifiable(_entries!);
  }

  Future<List<SafetyLibraryEntry>> search(
    String query, {
    String? category,
    String language = 'en',
  }) async {
    await load();
    final needle = query.trim().toLowerCase();
    return _entries!
        .where((entry) {
          if (category != null && entry.category != category) return false;
          if (needle.isEmpty) return true;
          final haystack = <String>[
            entry.title(language),
            entry.summary(language),
            entry.body(language),
            ...entry.tags,
          ].join(' ').toLowerCase();
          return haystack.contains(needle);
        })
        .toList(growable: false);
  }

  Future<SafetyLibraryEntry?> byId(String id) async {
    await load();
    for (final entry in _entries!) {
      if (entry.id == id) return entry;
    }
    return null;
  }
}
