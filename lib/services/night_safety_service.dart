import 'dart:convert';

import 'package:http/http.dart' as http;

import 'route_service.dart';

class NightLightCell {
  const NightLightCell({
    required this.center,
    required this.lightingConfidence,
  });

  final GeoPoint center;
  final double lightingConfidence;
}

class NightLightGrid {
  const NightLightGrid({
    required this.available,
    required this.observedAt,
    required this.source,
    required this.cells,
    required this.message,
  });

  final bool available;
  final DateTime? observedAt;
  final String source;
  final List<NightLightCell> cells;
  final String message;

  double confidenceAt(GeoPoint point) {
    if (cells.isEmpty) return 0;
    NightLightCell nearest = cells.first;
    var nearestDistance = double.infinity;
    for (final cell in cells) {
      final distance =
          (cell.center.latitude - point.latitude).abs() +
          (cell.center.longitude - point.longitude).abs();
      if (distance < nearestDistance) {
        nearest = cell;
        nearestDistance = distance;
      }
    }
    return nearest.lightingConfidence;
  }
}

abstract interface class NightSafetyService {
  Future<NightLightGrid> loadGrid();
}

class BackendNightSafetyService implements NightSafetyService {
  BackendNightSafetyService({required this.endpoint, http.Client? client})
    : _client = client ?? http.Client();

  final Uri endpoint;
  final http.Client _client;

  @override
  Future<NightLightGrid> loadGrid() async {
    final response = await _client
        .get(endpoint)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Night data service returned ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final rawCells = decoded['cells'] as List? ?? const <dynamic>[];
    return NightLightGrid(
      available: decoded['available'] == true,
      observedAt: DateTime.tryParse(decoded['observedAt']?.toString() ?? ''),
      source: decoded['source']?.toString() ?? 'Night-light grid',
      cells: rawCells
          .whereType<Map<String, dynamic>>()
          .map((cell) {
            return NightLightCell(
              center: GeoPoint(
                (cell['lat'] as num).toDouble(),
                (cell['lng'] as num).toDouble(),
              ),
              lightingConfidence:
                  ((cell['lightingConfidence'] as num?)?.toDouble() ?? 0).clamp(
                    0,
                    1,
                  ),
            );
          })
          .toList(growable: false),
      message: decoded['message']?.toString() ?? 'Night evidence loaded.',
    );
  }
}

class UnavailableNightSafetyService implements NightSafetyService {
  @override
  Future<NightLightGrid> loadGrid() async => const NightLightGrid(
    available: false,
    observedAt: null,
    source: 'Not available',
    cells: <NightLightCell>[],
    message:
        'Night-light evidence is not available yet; guidance is conservative.',
  );
}

NightSafetyService createNightSafetyService() {
  const endpoint = String.fromEnvironment('SAFEREACH_NIGHT_ENDPOINT');
  if (endpoint.trim().isEmpty) return UnavailableNightSafetyService();
  return BackendNightSafetyService(endpoint: Uri.parse(endpoint));
}
