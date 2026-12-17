import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum LocationSource { liveGps, lastKnown, demo }

class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.source,
  });

  final double latitude;
  final double longitude;
  final LocationSource source;

  String get formattedCoords =>
      '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';

  String get mapsUrl => 'https://maps.google.com/?q=$formattedCoords';

  String get sourceLabel {
    switch (source) {
      case LocationSource.liveGps:
        return 'Live GPS';
      case LocationSource.lastKnown:
        return 'Last-Known GPS';
      case LocationSource.demo:
        return 'Demo Coords';
    }
  }
}

/// Zero-network offline landmark resolver using bundled coordinates and
/// Haversine distance. Adds human-readable context inside the <160-char SMS
/// even when the recipient cannot open a map link.
class OfflineLandmarkResolver {
  static const List<({String name, double lat, double lng})> _landmarks =
      <({String name, double lat, double lng})>[
    // Yangon & Myanmar key urban centers
    (name: 'Sule, Yangon', lat: 16.7745, lng: 96.1588),
    (name: 'Shwedagon, Yangon', lat: 16.7984, lng: 96.1496),
    (name: 'Hledan, Yangon', lat: 16.8260, lng: 96.1304),
    (name: 'Inya Lake, Yangon', lat: 16.8342, lng: 96.1462),
    (name: 'Yankin, Yangon', lat: 16.8355, lng: 96.1682),
    (name: 'Tamwe, Yangon', lat: 16.8112, lng: 96.1763),
    (name: 'Mandalay Central', lat: 21.9588, lng: 96.0891),
    (name: 'Naypyidaw', lat: 19.7633, lng: 96.0785),
    // Singapore demo & urban centers
    (name: 'Central SG', lat: 1.3521, lng: 103.8198),
    (name: 'Marina Bay, SG', lat: 1.2834, lng: 103.8607),
    (name: 'Orchard, SG', lat: 1.3048, lng: 103.8318),
    (name: 'Changi, SG', lat: 1.3644, lng: 103.9915),
    // Regional hubs
    (name: 'Bangkok Central', lat: 13.7563, lng: 100.5018),
    (name: 'Kuala Lumpur', lat: 3.1390, lng: 101.6869),
  ];

  /// Returns a concise GSM-7 safe landmark label if within [maxDistanceKm].
  static String? resolveNearest(
    double latitude,
    double longitude, {
    double maxDistanceKm = 15.0,
  }) {
    String? bestName;
    double bestDist = maxDistanceKm;

    for (final landmark in _landmarks) {
      final d = _haversineKm(latitude, longitude, landmark.lat, landmark.lng);
      if (d <= bestDist) {
        bestDist = d;
        bestName = landmark.name;
      }
    }
    return bestName;
  }

  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);
}

enum SmsStatus {
  sent,
  failedPermission,
  failedNoSim,
  error;

  bool get isSuccess => this == SmsStatus.sent;

  String get wireCode {
    switch (this) {
      case SmsStatus.sent:
        return 'SENT';
      case SmsStatus.failedPermission:
        return 'FAILED_PERMISSION';
      case SmsStatus.failedNoSim:
        return 'FAILED_NO_SIM';
      case SmsStatus.error:
        return 'ERROR';
    }
  }

  String get userMessage {
    switch (this) {
      case SmsStatus.sent:
        return 'Confirmed via carrier SmsManager';
      case SmsStatus.failedPermission:
        return 'SEND_SMS permission missing — tap CALL NOW';
      case SmsStatus.failedNoSim:
        return 'No active SIM / carrier signal — tap CALL NOW';
      case SmsStatus.error:
        return 'Carrier dispatch error — tap CALL NOW';
    }
  }

  static SmsStatus fromWireCode(String? code) {
    switch (code) {
      case 'SENT':
        return SmsStatus.sent;
      case 'FAILED_PERMISSION':
        return SmsStatus.failedPermission;
      case 'FAILED_NO_SIM':
        return SmsStatus.failedNoSim;
      default:
        return SmsStatus.error;
    }
  }
}

enum CallDispatchResult {
  actionCall,
  actionDial,
  simulated,
  error;

  String get label {
    switch (this) {
      case CallDispatchResult.actionCall:
        return 'ACTION_CALL';
      case CallDispatchResult.actionDial:
        return 'ACTION_DIAL';
      case CallDispatchResult.simulated:
        return 'WEB DEMO DIALER';
      case CallDispatchResult.error:
        return 'CALL ERROR';
    }
  }
}

/// Platform-isolated interface so Android uses native Kotlin MethodChannel
/// while Flutter Web / desktop runs cleanly with mock responses.
abstract class PlatformSosService {
  bool get isNativeAndroid;

  Future<LocationFix?> getLocationWithFallback({
    required bool useDemoCoords,
    int timeoutMs = 3500,
  });

  Future<SmsStatus> sendSms({
    required String phone,
    required String message,
  });

  Future<CallDispatchResult> callEmergency(String phone);

  Future<int?> getBatteryLevel();

  Future<bool> speakOffline(String text);

  Future<void> stopSpeaking();

  Future<void> requestPermissions();
}

class AndroidMethodChannelSosService implements PlatformSosService {
  AndroidMethodChannelSosService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('com.safety.app/sos');

  final MethodChannel _channel;

  @override
  bool get isNativeAndroid => true;

  @override
  Future<LocationFix?> getLocationWithFallback({
    required bool useDemoCoords,
    int timeoutMs = 3500,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getLocationWithFallback',
        <String, dynamic>{
          'useDemoCoords': useDemoCoords,
          'timeoutMs': timeoutMs,
        },
      );
      if (raw == null) return null;

      final lat = (raw['lat'] as num?)?.toDouble();
      final lng = (raw['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;

      final sourceStr = raw['source'] as String? ?? 'last_known';
      final source = switch (sourceStr) {
        'live_gps' => LocationSource.liveGps,
        'demo' => LocationSource.demo,
        _ => LocationSource.lastKnown,
      };

      return LocationFix(latitude: lat, longitude: lng, source: source);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<SmsStatus> sendSms({
    required String phone,
    required String message,
  }) async {
    try {
      final code = await _channel.invokeMethod<String>(
        'sendSms',
        <String, dynamic>{
          'phone': phone,
          'message': message,
        },
      );
      return SmsStatus.fromWireCode(code);
    } on PlatformException {
      return SmsStatus.error;
    } on MissingPluginException {
      return SmsStatus.error;
    }
  }

  @override
  Future<CallDispatchResult> callEmergency(String phone) async {
    try {
      final result = await _channel.invokeMethod<String>(
        'callEmergency',
        <String, dynamic>{'phone': phone},
      );
      switch (result) {
        case 'ACTION_CALL':
          return CallDispatchResult.actionCall;
        case 'ACTION_DIAL':
          return CallDispatchResult.actionDial;
        default:
          return CallDispatchResult.error;
      }
    } on PlatformException {
      return CallDispatchResult.error;
    } on MissingPluginException {
      return CallDispatchResult.error;
    }
  }

  @override
  Future<int?> getBatteryLevel() async {
    try {
      final level = await _channel.invokeMethod<int>('getBatteryLevel');
      if (level != null && level >= 0 && level <= 100) return level;
      return null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> speakOffline(String text) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'speakOffline',
        <String, dynamic>{'text': text},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> stopSpeaking() async {
    try {
      await _channel.invokeMethod<dynamic>('stopSpeaking');
    } on PlatformException {
      // Ignore gracefully.
    } on MissingPluginException {
      // Ignore gracefully.
    }
  }

  @override
  Future<void> requestPermissions() async {
    try {
      await _channel.invokeMethod<dynamic>('requestPermissions');
    } on PlatformException {
      // Handled gracefully when individual actions report FAILED_PERMISSION.
    } on MissingPluginException {
      // Ignore in non-Android test environments.
    }
  }
}

class MockWebSosService implements PlatformSosService {
  MockWebSosService({
    this.simulatedDelay = const Duration(milliseconds: 180),
  });

  final Duration simulatedDelay;

  static const double demoLat = 1.3521;
  static const double demoLng = 103.8198;

  @override
  bool get isNativeAndroid => false;

  @override
  Future<LocationFix?> getLocationWithFallback({
    required bool useDemoCoords,
    int timeoutMs = 3500,
  }) async {
    await Future<void>.delayed(simulatedDelay);
    if (useDemoCoords) {
      return const LocationFix(
        latitude: demoLat,
        longitude: demoLng,
        source: LocationSource.demo,
      );
    }
    return null;
  }

  @override
  Future<SmsStatus> sendSms({
    required String phone,
    required String message,
  }) async {
    await Future<void>.delayed(simulatedDelay);
    if (phone.trim().isEmpty) return SmsStatus.error;
    return SmsStatus.sent;
  }

  @override
  Future<CallDispatchResult> callEmergency(String phone) async {
    if (phone.trim().isEmpty) return CallDispatchResult.error;
    return CallDispatchResult.simulated;
  }

  @override
  Future<int?> getBatteryLevel() async => 24;

  @override
  Future<bool> speakOffline(String text) async => true;

  @override
  Future<void> stopSpeaking() async {}

  @override
  Future<void> requestPermissions() async {}
}

PlatformSosService createPlatformSosService() {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return AndroidMethodChannelSosService();
  }
  return MockWebSosService();
}
