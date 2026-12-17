import 'dart:convert';

import 'package:http/http.dart' as http;

import 'route_service.dart';

class PlaceSearchResult {
  const PlaceSearchResult({
    required this.id,
    required this.label,
    required this.location,
  });

  final String id;
  final String label;
  final GeoPoint location;
}

abstract interface class PlaceSearchService {
  Future<List<PlaceSearchResult>> search(String query);
}

class BackendPlaceSearchService implements PlaceSearchService {
  BackendPlaceSearchService({required this.endpoint, http.Client? client})
    : _client = client ?? http.Client();

  final Uri endpoint;
  final http.Client _client;

  @override
  Future<List<PlaceSearchResult>> search(String query) async {
    final uri = endpoint.replace(
      queryParameters: <String, String>{
        ...endpoint.queryParameters,
        'q': query,
      },
    );
    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Search service returned ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['results'] is! List) {
      throw const FormatException('Search response has no results');
    }
    return (decoded['results'] as List)
        .whereType<Map<String, dynamic>>()
        .map(
          (result) => PlaceSearchResult(
            id: result['id']?.toString() ?? result['label'].toString(),
            label: result['label']?.toString() ?? 'Yangon place',
            location: GeoPoint(
              (result['lat'] as num).toDouble(),
              (result['lng'] as num).toDouble(),
            ),
          ),
        )
        .toList(growable: false);
  }
}

class DemoPlaceSearchService implements PlaceSearchService {
  static const List<PlaceSearchResult> places = <PlaceSearchResult>[
    PlaceSearchResult(
      id: 'sule-pagoda',
      label: 'Sule Pagoda, Yangon',
      location: GeoPoint(16.7745, 96.1588),
    ),
    PlaceSearchResult(
      id: 'shwedagon-pagoda',
      label: 'Shwedagon Pagoda, Yangon',
      location: GeoPoint(16.7984, 96.1496),
    ),
    PlaceSearchResult(
      id: 'yangon-central-station',
      label: 'Yangon Central Railway Station',
      location: GeoPoint(16.7841, 96.1627),
    ),
  ];

  @override
  Future<List<PlaceSearchResult>> search(String query) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return const <PlaceSearchResult>[];
    return places
        .where((place) => place.label.toLowerCase().contains(normalized))
        .toList(growable: false);
  }
}

PlaceSearchService createPlaceSearchService() {
  const endpoint = String.fromEnvironment('SAFEREACH_SEARCH_ENDPOINT');
  if (endpoint.trim().isEmpty) return DemoPlaceSearchService();
  return BackendPlaceSearchService(endpoint: Uri.parse(endpoint));
}
