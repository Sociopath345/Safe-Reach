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
        return 'Dispatched via SmsManager';
      case SmsStatus.failedPermission:
        return 'SEND_SMS permission missing — tap CALL NOW';
      case SmsStatus.failedNoSim:
        return 'No active SIM detected — tap CALL NOW';
      case SmsStatus.error:
        return 'SMS dispatch error — tap CALL NOW';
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
  Future<void> requestPermissions() async {}
}

PlatformSosService createPlatformSosService() {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return AndroidMethodChannelSosService();
  }
  return MockWebSosService();
}
