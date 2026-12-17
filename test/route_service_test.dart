import 'package:flutter_test/flutter_test.dart';

import 'package:safereach/services/route_service.dart';

void main() {
  test('demo route provides Yangon walking guidance and safe points', () async {
    final plan = await DemoRouteService().walkingRoute(
      origin: DemoRouteService.defaultOrigin,
      destination: DemoRouteService.defaultDestination,
    );

    expect(plan.isFallback, isTrue);
    expect(plan.primaryRoute.points.length, greaterThanOrEqualTo(2));
    expect(plan.primaryRoute.distanceMeters, greaterThan(0));
    expect(plan.safePoints, hasLength(2));
  });

  test('route labels are readable for the pilot UI', () {
    const route = WalkingRoute(
      id: 'test',
      points: <GeoPoint>[GeoPoint(0, 0), GeoPoint(1, 1)],
      distanceMeters: 1250,
      durationSeconds: 601,
      quality: 'balanced',
      message: 'Stay on route',
    );

    expect(route.distanceLabel, '1.3 km');
    expect(route.durationLabel, '11 min walk');
  });
}
