import 'package:material_ui/material_ui.dart';
import 'package:maplibre/maplibre.dart';

import '../services/route_service.dart';

class SafeRouteScreen extends StatefulWidget {
  const SafeRouteScreen({super.key, required this.onSos});

  final VoidCallback onSos;

  @override
  State<SafeRouteScreen> createState() => _SafeRouteScreenState();
}

class _SafeRouteScreenState extends State<SafeRouteScreen> {
  final RouteService _routeService = createRouteService();
  RoutePlan? _plan;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    try {
      final plan = await _routeService.walkingRoute(
        origin: DemoRouteService.defaultOrigin,
        destination: DemoRouteService.defaultDestination,
      );
      if (mounted) setState(() => _plan = plan);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      backgroundColor: const Color(0xFF071217),
      appBar: AppBar(
        backgroundColor: const Color(0xFF071217),
        foregroundColor: Colors.white,
        title: const Text(
          'Safer walk',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Send SOS',
            onPressed: widget.onSos,
            icon: const Icon(Icons.sos_rounded, color: Color(0xFFFF6B6B)),
          ),
        ],
      ),
      body: plan == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator(color: Color(0xFF55E0C1))
                  : Text(
                      'Could not load route: $_error',
                      style: const TextStyle(color: Colors.white),
                    ),
            )
          : _RouteBody(plan: plan, onSos: widget.onSos),
    );
  }
}

class _RouteBody extends StatelessWidget {
  const _RouteBody({required this.plan, required this.onSos});

  final RoutePlan plan;
  final VoidCallback onSos;

  @override
  Widget build(BuildContext context) {
    final route = plan.primaryRoute;
    return Column(
      children: <Widget>[
        Expanded(child: _MapPreview(plan: plan)),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: const BoxDecoration(
            color: Color(0xFF10232A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(
                      Icons.directions_walk_rounded,
                      color: Color(0xFF55E0C1),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${route.distanceLabel} · ${route.durationLabel}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    if (plan.isFallback)
                      const Chip(
                        label: Text(
                          'PILOT',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        visualDensity: VisualDensity.compact,
                        backgroundColor: Color(0xFF233D3C),
                        labelStyle: TextStyle(color: Color(0xFF55E0C1)),
                      ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  plan.statusMessage,
                  style: const TextStyle(
                    color: Color(0xFFB5C7CA),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onSos,
                        icon: const Icon(Icons.sos_rounded),
                        label: const Text('SOS'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFF8B8B),
                          side: const BorderSide(color: Color(0xFFFF6B6B)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: () {},
                        icon: const Icon(Icons.shield_outlined),
                        label: const Text('Follow safest route'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF178C78),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MapPreview extends StatelessWidget {
  const _MapPreview({required this.plan});

  final RoutePlan plan;

  @override
  Widget build(BuildContext context) {
    final route = plan.primaryRoute;
    final routePoints = route.points
        .map((point) => Geographic(lon: point.longitude, lat: point.latitude))
        .toList(growable: false);
    final safePoints = plan.safePoints
        .map(
          (safePoint) => Feature<Point>(
            geometry: Point(
              Geographic(
                lon: safePoint.location.longitude,
                lat: safePoint.location.latitude,
              ),
            ),
          ),
        )
        .toList(growable: false);
    return MapLibreMap(
      options: MapOptions(
        style: MapStyle.url('https://tiles.openfreemap.org/styles/liberty'),
        initCamera: CameraUpdate.position(
          center: routePoints.first,
          zoom: 12.5,
        ),
      ),
      layers: <Layer>[
        PolylineLayer(
          polylines: <Feature<LineString>>[
            Feature<LineString>(geometry: LineString.from(routePoints)),
          ],
          color: const .literal(Color(0xFF178C78)),
          width: const .literal(6),
        ),
        CircleLayer(
          points: <Feature<Point>>[
            Feature<Point>(geometry: Point(routePoints.first)),
            Feature<Point>(geometry: Point(routePoints.last)),
          ],
          color: const .literal(Color(0xFFFF6B6B)),
          radius: const .literal(8),
          strokeColor: const .literal(Colors.white),
          strokeWidth: const .literal(2),
        ),
        CircleLayer(
          points: safePoints,
          color: const .literal(Color(0xFF55E0C1)),
          radius: const .literal(7),
          strokeColor: const .literal(Colors.white),
          strokeWidth: const .literal(2),
        ),
      ],
      children: const <Widget>[
        SourceAttribution(alignment: Alignment.bottomRight),
        MapScalebar(alignment: Alignment.bottomLeft),
      ],
    );
  }
}

// ignore: unused_element, retained as the offline visual fallback for tile outages.
class _FallbackMap extends StatelessWidget {
  const _FallbackMap({required this.plan, required this.reason});

  final RoutePlan plan;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final route = plan.primaryRoute;
    return Container(
      margin: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFF12343B), Color(0xFF0B2029)],
        ),
      ),
      child: Stack(
        children: <Widget>[
          CustomPaint(
            painter: _RoutePainter(route: route),
            size: Size.infinite,
          ),
          const Positioned(
            left: 18,
            top: 18,
            child: Text(
              'YANGON · WALKING PILOT',
              style: TextStyle(
                color: Color(0xFF55E0C1),
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ),
          Positioned(
            left: 18,
            bottom: 18,
            right: 18,
            child: Text(
              reason,
              style: const TextStyle(color: Color(0xFFB5C7CA)),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter({required this.route});

  final WalkingRoute route;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i < route.points.length; i++) {
      final x = 28 + (i / (route.points.length - 1)) * (size.width - 56);
      final y = size.height * (0.32 + (i.isEven ? 0.18 : -0.08));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF55E0C1)
        ..strokeWidth = 6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.route.id != route.id;
}
