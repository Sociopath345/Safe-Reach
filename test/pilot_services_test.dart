import 'package:flutter_test/flutter_test.dart';

import 'package:safereach/services/night_safety_service.dart';
import 'package:safereach/services/place_search_service.dart';
import 'package:safereach/services/route_service.dart';

void main() {
  test('demo search returns Yangon destinations only', () async {
    final results = await DemoPlaceSearchService().search('Sule');
    expect(results, hasLength(1));
    expect(results.single.location.latitude, closeTo(16.7745, 0.0001));
  });

  test('night grid uses the nearest precomputed cell', () {
    const grid = NightLightGrid(
      available: true,
      observedAt: null,
      source: 'test',
      message: 'loaded',
      cells: <NightLightCell>[
        NightLightCell(center: GeoPoint(16.8, 96.1), lightingConfidence: 0.8),
        NightLightCell(center: GeoPoint(16.9, 96.2), lightingConfidence: 0.2),
      ],
    );

    expect(grid.confidenceAt(const GeoPoint(16.81, 96.11)), closeTo(0.8, 0.01));
  });
}
