import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:material_ui/material_ui.dart';
import 'package:maplibre/maplibre.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../services/assistant_service.dart';
import '../services/place_search_service.dart';
import '../services/night_safety_service.dart';
import '../services/route_service.dart';
import '../services/voice_preferences.dart';
import '../widgets/language_pill.dart';

class SafeRouteScreen extends StatefulWidget {
  const SafeRouteScreen({
    super.key,
    required this.onSos,
    required this.isMyanmar,
    required this.onToggleLanguage,
  });

  final VoidCallback onSos;
  final bool isMyanmar;
  final VoidCallback onToggleLanguage;

  @override
  State<SafeRouteScreen> createState() => _SafeRouteScreenState();
}

class _SafeRouteScreenState extends State<SafeRouteScreen> {
  final RouteService _routeService = createRouteService();
  final PlaceSearchService _searchService = createPlaceSearchService();
  final NightSafetyService _nightSafetyService = createNightSafetyService();
  final AssistantService? _assistantService = createAssistantService();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  List<PlaceSearchResult> _searchResults = const <PlaceSearchResult>[];
  bool _isSearching = false;
  bool _speechReady = false;
  bool _isListening = false;
  bool _assistantBusy = false;
  String? _assistantMessage;
  int _voiceGeneration = 0;
  bool _isFollowingRoute = false;
  StreamSubscription<geo.Position>? _routePositionSubscription;
  GeoPoint _origin = DemoRouteService.defaultOrigin;
  GeoPoint _destination = DemoRouteService.defaultDestination;
  RoutePlan? _plan;
  NightLightGrid? _nightGrid;
  Object? _error;

  @override
  void initState() {
    super.initState();
    configureBritishFemaleVoice(_tts);
    _loadRoute();
    _loadNightGrid();
    _initializeSpeech();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _routePositionSubscription?.cancel();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  Future<void> _initializeSpeech() async {
    final ready = await _speech.initialize(
      onStatus: (status) {
        if (mounted && status == 'notListening') {
          setState(() => _isListening = false);
        }
      },
      onError: (_) {
        if (mounted) setState(() => _isListening = false);
      },
    );
    if (mounted) setState(() => _speechReady = ready);
  }

  Future<void> _toggleVoice() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    if (_assistantBusy) {
      _voiceGeneration++;
      await _tts.stop();
      if (mounted) setState(() => _assistantBusy = false);
    }
    if (!_speechReady) {
      if (mounted) {
        setState(
          () => _assistantMessage =
              'Microphone permission is not available on this device.',
        );
      }
      return;
    }
    await _tts.stop();
    if (mounted) {
      setState(() {
        _isListening = true;
        _assistantMessage = 'Listening…';
      });
    }
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        listenFor: Duration(seconds: 12),
        pauseFor: Duration(seconds: 3),
        partialResults: false,
      ),
      onResult: (result) {
        if (result.finalResult) _askAssistant(result.recognizedWords);
      },
    );
  }

  Future<void> _askAssistant(String transcript) async {
    final generation = ++_voiceGeneration;
    await _speech.stop();
    if (mounted) {
      setState(() {
        _isListening = false;
        _assistantBusy = true;
        _assistantMessage = 'Thinking…';
      });
    }
    if (_assistantService == null) {
      if (mounted) {
        setState(() {
          _assistantBusy = false;
          _assistantMessage = 'JARVIS is ready when the secure assistant endpoint is connected.';
        });
      }
      return;
    }
    try {
      final answer = await _assistantService.ask(
        AssistantRequest(transcript: transcript, plan: _plan),
      );
      if (generation != _voiceGeneration || !mounted) return;
      await _tts.speak(answer.spokenText);
      if (mounted) {
        setState(() {
          _assistantBusy = false;
          _assistantMessage = answer.text;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _assistantBusy = false;
          _assistantMessage = 'JARVIS is unavailable. SOS and safe-point details remain available.';
        });
      }
    }
  }

  void _followSafestRoute() {
    if (_plan == null) return;
    _routePositionSubscription?.cancel();
    setState(() {
      _isFollowingRoute = true;
      _assistantMessage = _plan!.isFallback
          ? 'Preview following is active. GPS deviation checks are enabled.'
          : 'Following the selected route. Keep SOS available if anything feels unsafe.';
    });
    _routePositionSubscription =
        geo.Geolocator.getPositionStream(
          locationSettings: const geo.LocationSettings(
            accuracy: geo.LocationAccuracy.high,
            distanceFilter: 20,
          ),
        ).listen(
          (position) {
            final route = _plan?.primaryRoute;
            if (route == null || !mounted) return;
            final nearest = route.points
                .map(
                  (point) => geo.Geolocator.distanceBetween(
                    position.latitude,
                    position.longitude,
                    point.latitude,
                    point.longitude,
                  ),
                )
                .reduce((a, b) => a < b ? a : b);
            if (nearest > 120) {
              setState(
                () => _assistantMessage = 'You appear off route. Recalculating from your current location…',
              );
              _origin = GeoPoint(position.latitude, position.longitude);
              _loadRoute();
            }
          },
          onError: (_) {
            if (mounted) {
              setState(
                () => _assistantMessage =
                    'Live location tracking is unavailable; keep SOS ready.',
              );
            }
          },
        );
  }

  void _onOriginChanged(GeoPoint origin) {
    _origin = origin;
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    final destination = _destination;
    try {
      final plan = await _routeService.walkingRoute(
        origin: _origin,
        destination: destination,
      );
      if (mounted) setState(() => _plan = plan);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _loadNightGrid() async {
    final grid = await _nightSafetyService.loadGrid();
    if (mounted) setState(() => _nightGrid = grid);
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      final query = value.trim();
      if (query.length < 2) {
        if (mounted) {
          setState(() => _searchResults = const <PlaceSearchResult>[]);
        }
        return;
      }
      setState(() => _isSearching = true);
      try {
        final results = await _searchService.search(query);
        if (mounted) {
          setState(() {
            _searchResults = results;
            _isSearching = false;
          });
        }
      } catch (_) {
        final demoResults = await DemoPlaceSearchService().search(query);
        if (mounted) {
          setState(() {
            _searchResults = demoResults;
            _isSearching = false;
          });
        }
      }
    });
  }

  void _selectDestination(PlaceSearchResult place) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _destination = place.location;
      _searchController.text = place.label;
      _searchResults = const <PlaceSearchResult>[];
      _plan = null;
    });
    _loadRoute();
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
          LanguagePill(
            isMyanmar: widget.isMyanmar,
            onToggle: widget.onToggleLanguage,
          ),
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
          : _RouteBody(
              plan: plan,
              onSos: widget.onSos,
              searchController: _searchController,
              searchResults: _searchResults,
              isSearching: _isSearching,
              onSearchChanged: _onSearchChanged,
              onDestinationSelected: _selectDestination,
              onOriginChanged: _onOriginChanged,
              nightGrid: _nightGrid,
              isListening: _isListening,
              assistantBusy: _assistantBusy,
              assistantMessage: _assistantMessage,
              onVoicePressed: _toggleVoice,
              isFollowingRoute: _isFollowingRoute,
              onFollowRoute: _followSafestRoute,
            ),
    );
  }
}

class _RouteBody extends StatelessWidget {
  const _RouteBody({
    required this.plan,
    required this.onSos,
    required this.searchController,
    required this.searchResults,
    required this.isSearching,
    required this.onSearchChanged,
    required this.onDestinationSelected,
    required this.onOriginChanged,
    required this.nightGrid,
    required this.isListening,
    required this.assistantBusy,
    required this.assistantMessage,
    required this.onVoicePressed,
    required this.isFollowingRoute,
    required this.onFollowRoute,
  });

  final RoutePlan plan;
  final VoidCallback onSos;
  final TextEditingController searchController;
  final List<PlaceSearchResult> searchResults;
  final bool isSearching;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<PlaceSearchResult> onDestinationSelected;
  final ValueChanged<GeoPoint> onOriginChanged;
  final NightLightGrid? nightGrid;
  final bool isListening;
  final bool assistantBusy;
  final String? assistantMessage;
  final VoidCallback onVoicePressed;
  final bool isFollowingRoute;
  final VoidCallback onFollowRoute;

  @override
  Widget build(BuildContext context) {
    final route = plan.primaryRoute;
    return Column(
      children: <Widget>[
        Expanded(
          child: Stack(
            children: <Widget>[
              _MapPreview(
                plan: plan,
                nightGrid: nightGrid,
                onOriginChanged: onOriginChanged,
              ),
              Positioned(
                top: 12,
                left: 14,
                right: 14,
                child: Column(
                  children: <Widget>[
                    TextField(
                      controller: searchController,
                      onChanged: onSearchChanged,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search a destination in Yangon',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: isSearching
                            ? const Padding(
                                padding: EdgeInsets.all(13),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.place_outlined),
                        filled: true,
                        fillColor: const Color(0xFF10232A),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (searchResults.isNotEmpty)
                      Material(
                        color: const Color(0xFF10232A),
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: Container(
                          constraints: const BoxConstraints(maxHeight: 180),
                          margin: const EdgeInsets.only(top: 5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFF24434A)),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: searchResults.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final place = searchResults[index];
                              return ListTile(
                                dense: true,
                                tileColor: const Color(0xFF10232A),
                                leading: const Icon(
                                  Icons.location_on_outlined,
                                  color: Color(0xFF55E0C1),
                                ),
                                title: Text(place.label),
                                onTap: () => onDestinationSelected(place),
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
                    const SizedBox(width: 6),
                    Chip(
                      label: Text(
                        nightGrid?.available == true
                            ? 'NIGHT DATA'
                            : 'CONSERVATIVE NIGHT',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: nightGrid?.available == true
                          ? const Color(0xFF233D3C)
                          : const Color(0xFF3E3021),
                      labelStyle: TextStyle(
                        color: nightGrid?.available == true
                            ? const Color(0xFF55E0C1)
                            : const Color(0xFFF5A623),
                      ),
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
                if (assistantMessage != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B1B2E),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: const Color(0xFF24434A)),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.auto_awesome,
                          color: Color(0xFF55E0C1),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            assistantMessage!,
                            style: const TextStyle(
                              color: Colors.white,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                        onPressed: isFollowingRoute ? null : onFollowRoute,
                        icon: Icon(
                          isFollowingRoute
                              ? Icons.navigation_rounded
                              : Icons.shield_outlined,
                        ),
                        label: Text(
                          isFollowingRoute
                              ? 'Following route'
                              : 'Follow safest route',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF178C78),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filled(
                      onPressed: onVoicePressed,
                      tooltip: isListening
                          ? 'Stop listening'
                          : assistantBusy
                          ? 'Interrupt JARVIS'
                          : 'Ask JARVIS',
                      icon: Icon(
                        isListening ? Icons.stop_rounded : Icons.mic_rounded,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: isListening
                            ? const Color(0xFFF5A623)
                            : const Color(0xFF245D75),
                        foregroundColor: Colors.white,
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

class _MapPreview extends StatefulWidget {
  const _MapPreview({
    required this.plan,
    required this.nightGrid,
    required this.onOriginChanged,
  });

  final RoutePlan plan;
  final NightLightGrid? nightGrid;
  final ValueChanged<GeoPoint> onOriginChanged;

  @override
  State<_MapPreview> createState() => _MapPreviewState();
}

class _MapPreviewState extends State<_MapPreview> {
  final StreamController<UserLocation> _locations =
      StreamController<UserLocation>.broadcast();
  bool _locating = false;
  String? _locationMessage;
  Geographic? _userPosition;
  MapController? _mapController;

  @override
  void dispose() {
    _locations.close();
    super.dispose();
  }

  Future<void> _showUserLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationMessage = null;
    });
    try {
      if (!await geo.Geolocator.isLocationServiceEnabled()) {
        throw Exception('Turn on location services to find you.');
      }
      var permission = await geo.Geolocator.checkPermission();
      if (permission == geo.LocationPermission.denied) {
        permission = await geo.Geolocator.requestPermission();
      }
      if (permission == geo.LocationPermission.denied ||
          permission == geo.LocationPermission.deniedForever) {
        throw Exception('Location permission is unavailable.');
      }
      final position = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
        ),
      );
      final userPosition = Geographic(
        lon: position.longitude,
        lat: position.latitude,
      );
      if (mounted) {
        setState(() => _userPosition = userPosition);
      }
      widget.onOriginChanged(GeoPoint(position.latitude, position.longitude));
      _locations.add(
        UserLocation(
          position: userPosition,
          accuracy: position.accuracy,
          heading: position.heading,
          timestamp: position.timestamp,
        ),
      );
      if (kIsWeb && _mapController != null) {
        await _mapController!.animateCamera(
          CameraUpdate.position(center: userPosition, zoom: 16),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _locationMessage = error.toString().replaceFirst(
            'Exception: ',
            '',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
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
    final nightPoints = widget.nightGrid?.available == true
        ? widget.nightGrid!.cells
              .map(
                (cell) => Feature<Point>(
                  geometry: Point(
                    Geographic(
                      lon: cell.center.longitude,
                      lat: cell.center.latitude,
                    ),
                  ),
                ),
              )
              .toList(growable: false)
        : const <Feature<Point>>[];
    return Stack(
      children: <Widget>[
        MapLibreMap(
          onMapCreated: (controller) => _mapController = controller,
          options: MapOptions(
            style: MapStyle.url('https://tiles.openfreemap.org/styles/liberty'),
            initCamera: CameraUpdate.points(
              routePoints,
              padding: const EdgeInsets.fromLTRB(56, 120, 56, 90),
              maxZoom: 14,
            ),
          ),
          layers: <Layer>[
            PolylineLayer(
              polylines: <Feature<LineString>>[
                Feature<LineString>(geometry: LineString.from(routePoints)),
              ],
              color: .literal(
                plan.isFallback
                    ? const Color(0xFFF5A623)
                    : const Color(0xFF178C78),
              ),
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
            if (nightPoints.isNotEmpty)
              CircleLayer(
                points: nightPoints,
                color: const .literal(Color(0xFFF5A623)),
                radius: const .literal(5),
              ),
            if (_userPosition != null)
              CircleLayer(
                points: <Feature<Point>>[
                  Feature<Point>(geometry: Point(_userPosition!)),
                ],
                color: const .literal(Color(0xFF1D9BF0)),
                radius: const .literal(9),
                strokeColor: const .literal(Colors.white),
                strokeWidth: const .literal(3),
              ),
          ],
          children: <Widget>[
            SourceAttribution(alignment: Alignment.bottomRight),
            MapScalebar(alignment: Alignment.bottomLeft),
            if (!kIsWeb)
              UserLocationLayer(
                locations: _locations.stream,
                tracking: UserLocationTracking.position,
                trackingZoom: 16,
              ),
          ],
        ),
        Positioned(
          bottom: 24,
          right: 18,
          child: FloatingActionButton.small(
            heroTag: 'your-location',
            onPressed: _locating ? null : _showUserLocation,
            backgroundColor: const Color(0xFF10232A),
            foregroundColor: const Color(0xFF55E0C1),
            child: _locating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.my_location_rounded),
          ),
        ),
        if (_locationMessage != null)
          Positioned(
            bottom: 28,
            left: 18,
            right: 72,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xEE10232A),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Text(
                  _locationMessage!,
                  style: const TextStyle(
                    color: Color(0xFFF5A623),
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ),
        if (plan.isFallback)
          Positioned(
            left: 18,
            bottom: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xDD10232A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF5A623)),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(
                  'Demo preview · live route not connected',
                  style: TextStyle(
                    color: Color(0xFFF5A623),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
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
