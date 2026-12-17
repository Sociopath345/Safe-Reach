# SafeReach (ဘေးကင်းလက်လှမ်း) — Offline-First Personal Safety App

A compact, single-screen personal safety app built with **Flutter (Dart)** and a native **Android Kotlin `MethodChannel`** (`com.safety.app/sos`) for direct offline SMS with carrier delivery receipts, GPS lookup with fallback, battery telemetry, and emergency calling (`ACTION_CALL` → `ACTION_DIAL`).

## Core Features
- **1.5s Hold-to-SOS Beacon:** Sculpted tactical orb with radar reticle, sweep-gradient charge ring, staged haptic feedback, and clean early-release reset.
- **Closed-Loop Carrier SMS + Backup Cascade:** Native Android `SmsManager` with `PendingIntent`/`BroadcastReceiver` receipt verification; automatically cascades to **Backup Contact #2** on carrier failure or 15-second unconfirmed escalation.
- **Enriched `<160`-Char Offline SMS:** Packs **device battery %** (`Bat:24%`) and a zero-network **offline nearest landmark** (`Near Sule, Yangon` / `Near Central SG`) alongside the Google Maps link (or fallback text).
- **Panic-Proof UX:** 1-tap **`EN / မြန်မာ`** bilingual HUD toggle, **Stealth Dim Mode** during Active SOS, and a collapsible zero-data **Offline Quick-Action Card**.
- **Demo Controls Sheet:** Toggle `Simulate No Data`, `Use Demo Coords`, `Simulate #1 Carrier Fail`, and edit Primary (#1) & Backup (#2) emergency phone numbers.
- **Web Live Demo Ready:** Platform calls are cleanly isolated behind `PlatformSosService` (`AndroidMethodChannelSosService` on Android, `MockWebSosService` on Flutter Web).

## Project Structure
- `lib/main.dart` — Branded dark HUD, bilingual switcher, Demo Controls sheet, Active SOS + Stealth overlay, and Offline Quick-Action Card.
- `lib/services/sos_service.dart` — `PlatformSosService`, `OfflineLandmarkResolver`, `AndroidMethodChannelSosService`, and `MockWebSosService`.
- `lib/services/orchestrator.dart` — Closed-loop `SosOrchestrator` (`[00:00]` context/GPS/battery/landmark → `[00:01]` carrier SMS + failover → `[00:15]` escalation + Backup #2 cascade → `I'm Safe` reset).
- `lib/widgets/hold_button.dart` — `HoldSosButton` and `HoldSafeButton`.
- `android/app/src/main/kotlin/com/safety/app/safereach/MainActivity.kt` — Native `com.safety.app/sos` `MethodChannel` (`getLocationWithFallback`, `sendSms` with carrier `PendingIntent`, `callEmergency`, `getBatteryLevel`, `requestPermissions`).
- `.github/workflows/build.yml` — Automated CI/CD building the Android release APK artifact and deploying Flutter Web to GitHub Pages.

## Build & Run Commands

### Android APK
```bash
flutter pub get
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

### Flutter Web Demo
```bash
flutter run -d chrome
# Production build:
flutter build web --release
```

### Analysis & Tests
```bash
flutter analyze
flutter test
```
# Yangon safer walking pilot

The first map slice is available from the home screen’s **Find a safer walking route** action. It includes a Yangon walking preview, a conservative fallback route, and curated safe-point examples. SOS remains available from the route screen.

## Maps and routing setup

SafeReach uses MapLibre for rendering, so the app does not require a Google Maps API key. The pilot style uses OpenFreeMap tiles and includes MapLibre/OpenStreetMap attribution.

```powershell
flutter run -d android
```

For live walking routes, deploy a small OSRM/Valhalla-compatible endpoint and pass its URL at build time:

```powershell
flutter run -d android `
  --dart-define=SAFEREACH_ROUTE_ENDPOINT=https://your-domain.example/routes `
```

The endpoint receives `origin`, `destination`, and `mode: WALK`; it returns `routes` with `id`, `distanceMeters`, `durationSeconds`, `quality`, `message`, and a `polyline` array of `{lat, lng}` points. If the endpoint is absent or unavailable, the app shows the Yangon pilot preview and labels it as fallback guidance.

## Optional pilot backend

The `backend/` folder contains a small Node backend that keeps Geoapify and Sargalay keys off the device. Run it with Node 20+:

```powershell
cd backend
$env:GEOAPIFY_API_KEY = 'your-geoapify-key'
$env:SARGALAY_API_KEY = 'your-sargalay-key'
npm start
```

Then run Flutter with:

```powershell
flutter run -d android `
  --dart-define=SAFEREACH_SEARCH_ENDPOINT=http://10.0.2.2:8787/search `
  --dart-define=SAFEREACH_ROUTE_ENDPOINT=http://10.0.2.2:8787/route `
  --dart-define=SAFEREACH_NIGHT_ENDPOINT=http://10.0.2.2:8787/night
```

The backend returns conservative night status until a generated `backend/data/yangon_night_grid.json` is present. Build that file from an approved, preprocessed Yangon grid with `npm run build:night-grid -- path/to/yangon-grid.json`; do not commit raw credentials or unverified lighting claims.

## One-command development

On Windows, the helper script starts the backend, supplies all Flutter endpoint flags, and stops the backend when Flutter exits:

```powershell
.\scripts\run_dev.ps1
```

Use the Android emulator instead of Chrome with:

```powershell
.\scripts\run_dev.ps1 -Device android
```

For a physical phone, pass the computer’s LAN address:

```powershell
.\scripts\run_dev.ps1 -Device android -HostAddress 192.168.1.10
```
