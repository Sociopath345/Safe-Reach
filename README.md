# SafeReach — Offline-First Personal Safety App

A compact, single-screen personal safety app built with **Flutter (Dart)** and a native **Android Kotlin `MethodChannel`** (`com.safety.app/sos`) for direct offline SMS (`SmsManager`), GPS lookup with fallback (`getCurrentLocation` → `getLastKnownLocation` → fallback text), and emergency calling (`ACTION_CALL` → `ACTION_DIAL`).

## Core Features
- **1.5s Hold-to-SOS Button:** Animated circular progress ring, staged haptic feedback, and clean reset on early release.
- **Offline-First GPS + Direct SMS:** Short-timeout GPS fix with `getLastKnownLocation()` fallback, GSM-7 `< 160` char SMS payload, and structured error handling (`SENT`, `FAILED_PERMISSION`, `FAILED_NO_SIM`, `ERROR`).
- **Active SOS & Lightweight Agentic Orchestrator:** Live decision log (`[00:00]` context & GPS assessment → `[00:01]` SMS verification → `[00:15]` autonomous escalation highlighting `CALL NOW` + follow-up SMS) and 1.5s Hold `I'm Safe` cancel flow.
- **Demo Controls Sheet:** Gear icon in the top-right toggles `Simulate No Data` (`ONLINE` / `SMS ONLY`), `Use Demo Coords`, and edits the emergency contact phone number.
- **Offline Quick-Action Card:** Collapsible zero-network checklist at the bottom of the screen.
- **Web Live Demo Ready:** Platform calls are isolated behind `PlatformSosService` (`AndroidMethodChannelSosService` on Android, `MockWebSosService` on Flutter Web).

## Project Structure
- `lib/main.dart` — Dark HUD single-screen UI, Demo Controls bottom sheet, Active SOS view, and Offline Quick-Action Card.
- `lib/services/sos_service.dart` — `PlatformSosService` interface, `AndroidMethodChannelSosService`, and `MockWebSosService`.
- `lib/services/orchestrator.dart` — `SosOrchestrator` state machine & `[00:00]` / `[00:01]` / `[00:15]` agentic loop.
- `lib/widgets/hold_button.dart` — `HoldSosButton` (circular ring) and `HoldSafeButton` (horizontal fill) with haptic feedback.
- `android/app/src/main/kotlin/com/safety/app/safereach/MainActivity.kt` — Native `com.safety.app/sos` `MethodChannel`.
- `android/app/src/main/AndroidManifest.xml` — `SEND_SMS`, `CALL_PHONE`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` permissions.

## Build & Run Commands

### Prerequisites
```bash
flutter pub get
```

### Android APK (Release / Debug)
```bash
# Build release APK (outputs build/app/outputs/flutter-apk/app-release.apk)
flutter build apk --release

# Or build debug APK for quick device install
flutter build apk --debug

# Run directly on a connected Android device
flutter run -d android
```

### Flutter Web Demo
```bash
# Run locally in Chrome
flutter run -d chrome

# Build production web bundle (outputs build/web/)
flutter build web --release
```

### Verify Analysis & Tests
```bash
flutter analyze
flutter test
```
