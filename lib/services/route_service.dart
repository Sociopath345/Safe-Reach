import 'dart:convert';

import 'package:http/http.dart' as http;

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  Map<String, double> toJson() => <String, double>{
    'lat': latitude,
    'lng': longitude,
  };
}

class SafePoint {
  const SafePoint({
    required this.id,
    required this.name,
    required this.location,
    required this.kind,
  });

  final String id;
  final String name;
  final GeoPoint location;
  final String kind;
}

class WalkingRoute {
  const WalkingRoute({
    required this.id,
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.quality,
    required this.message,
  });

  final String id;
  final List<GeoPoint> points;
  final int distanceMeters;
  final int durationSeconds;
  final String quality;
  final String message;

  String get distanceLabel => distanceMeters >= 1000
      ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
      : '$distanceMeters m';

  String get durationLabel {
    final minutes = (durationSeconds / 60).ceil();
    return '$minutes min walk';
  }
}

class RoutePlan {
  const RoutePlan({
    required this.routes,
    required this.origin,
    required this.destination,
    required this.safePoints,
    required this.isFallback,
    required this.statusMessage,
  });

  final List<WalkingRoute> routes;
  final GeoPoint origin;
  final GeoPoint destination;
  final List<SafePoint> safePoints;
  final bool isFallback;
  final String statusMessage;

  WalkingRoute get primaryRoute {
    if (routes.length == 1 || safePoints.isEmpty) return routes.first;
    int score(WalkingRoute route) {
      var pointsNearSafePlaces = 0;
      for (final safePoint in safePoints) {
        final near = route.points.any(
          (point) =>
              (point.latitude - safePoint.location.latitude).abs() < 0.012 &&
              (point.longitude - safePoint.location.longitude).abs() < 0.012,
        );
        if (near) pointsNearSafePlaces++;
      }
      // Safe-point coverage dominates; distance breaks ties conservatively.
      return pointsNearSafePlaces * 1000000 - route.distanceMeters;
    }

    return routes.reduce((a, b) => score(a) >= score(b) ? a : b);
  }
}

abstract interface class RouteService {
  Future<RoutePlan> walkingRoute({
    required GeoPoint origin,
    required GeoPoint destination,
  });
}

class BackendRouteService implements RouteService {
  BackendRouteService({
    required this.endpoint,
    http.Client? client,
    required this.fallback,
  }) : _client = client ?? http.Client();

  final Uri endpoint;
  final http.Client _client;
  final RouteService fallback;

  @override
  Future<RoutePlan> walkingRoute({
    required GeoPoint origin,
    required GeoPoint destination,
  }) async {
    try {
      final response = await _client
          .post(
            endpoint,
            headers: <String, String>{'content-type': 'application/json'},
            body: jsonEncode(<String, Object?>{
              'origin': origin.toJson(),
              'destination': destination.toJson(),
              'mode': 'WALK',
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Route service returned ${response.statusCode}');
      }
      return _parse(response.body, origin, destination);
    } catch (_) {
      final demo = await fallback.walkingRoute(
        origin: origin,
        destination: destination,
      );
      return RoutePlan(
        routes: demo.routes,
        origin: demo.origin,
        destination: demo.destination,
        safePoints: demo.safePoints,
        isFallback: true,
        statusMessage:
            'Live routing is unavailable. Showing conservative demo guidance.',
      );
    }
  }

  RoutePlan _parse(String body, GeoPoint origin, GeoPoint destination) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Route response must be an object');
    }
    final rawRoutes = decoded['routes'];
    if (rawRoutes is! List || rawRoutes.isEmpty) {
      throw const FormatException('Route response has no routes');
    }
    final routes = rawRoutes
        .whereType<Map<String, dynamic>>()
        .map((route) => _parseRoute(route, origin, destination))
        .toList();
    if (routes.isEmpty) {
      throw const FormatException('Route response has no valid routes');
    }
    return RoutePlan(
      routes: routes,
      origin: origin,
      destination: destination,
      safePoints: _parseSafePoints(decoded['safePoints']),
      isFallback: false,
      statusMessage: 'Route supplied by SafeReach routing service.',
    );
  }

  List<SafePoint> _parseSafePoints(Object? raw) {
    if (raw is! List) return const <SafePoint>[];
    return raw.whereType<Map<String, dynamic>>().map((point) {
      return SafePoint(
        id: point['id']?.toString() ?? point['name'].toString(),
        name: point['name']?.toString() ?? 'Verified safe point',
        kind: point['kind']?.toString() ?? 'public',
        location: GeoPoint(
          (point['lat'] as num).toDouble(),
          (point['lng'] as num).toDouble(),
        ),
      );
    }).toList(growable: false);
  }

  WalkingRoute _parseRoute(
    Map<String, dynamic> route,
    GeoPoint origin,
    GeoPoint destination,
  ) {
    final rawPoints = route['polyline'] ?? route['points'];
    final points = rawPoints is List
        ? rawPoints
              .whereType<Map<String, dynamic>>()
              .map(
                (point) => GeoPoint(
                  (point['lat'] as num).toDouble(),
                  (point['lng'] as num).toDouble(),
                ),
              )
              .toList()
        : <GeoPoint>[];
    if (points.length < 2) throw const FormatException('Route has no polyline');
    return WalkingRoute(
      id: route['id']?.toString() ?? 'route-${points.length}',
      points: points,
      distanceMeters: (route['distanceMeters'] as num?)?.toInt() ?? 0,
      durationSeconds: (route['durationSeconds'] as num?)?.toInt() ?? 0,
      quality: route['quality']?.toString() ?? 'unknown',
      message:
          route['message']?.toString() ?? 'Stay on the marked walking route.',
    );
  }
}

class DemoRouteService implements RouteService {
  static const GeoPoint defaultOrigin = GeoPoint(16.8409, 96.1735);
  static const GeoPoint defaultDestination = GeoPoint(16.7745, 96.1588);

  @override
  Future<RoutePlan> walkingRoute({
    required GeoPoint origin,
    required GeoPoint destination,
  }) async {
    final points = <GeoPoint>[
      origin,
      GeoPoint(
        origin.latitude + (destination.latitude - origin.latitude) * 0.33,
        origin.longitude + (destination.longitude - origin.longitude) * 0.28,
      ),
      GeoPoint(
        origin.latitude + (destination.latitude - origin.latitude) * 0.68,
        origin.longitude + (destination.longitude - origin.longitude) * 0.74,
      ),
      destination,
    ];
    return RoutePlan(
      routes: <WalkingRoute>[
        WalkingRoute(
          id: 'yangon-demo-walk',
          points: points,
          distanceMeters: 8200,
          durationSeconds: 5900,
          quality: 'demo',
          message: 'Use this as a pilot preview until the secured route endpoint is connected.',
        ),
      ],
      origin: origin,
      destination: destination,
      safePoints: <SafePoint>[
        SafePoint(
          id: 'yangon-safe-1',
          name: 'Verified public hospital',
          location: GeoPoint(16.8086, 96.1647),
          kind: 'staffed',
        ),
        SafePoint(
          id: 'yangon-safe-2',
          name: 'Open pharmacy corridor',
          location: GeoPoint(16.7878, 96.1608),
          kind: 'public',
        ),
      ],
      isFallback: true,
      statusMessage: 'Pilot preview: Yangon walking route with curated safe-point examples.',
    );
  }
}

RouteService createRouteService() {
  const endpoint = String.fromEnvironment('SAFEREACH_ROUTE_ENDPOINT');
  final demo = DemoRouteService();
  if (endpoint.trim().isEmpty) return demo;
  return BackendRouteService(endpoint: Uri.parse(endpoint), fallback: demo);
}
