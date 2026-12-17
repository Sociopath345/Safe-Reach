# SafeReach map, night guidance, and JARVIS voice assistant

SafeReach should become a simple safety companion with a functioning destination map, conservative night guidance, and an interruptible voice assistant. The user can choose a destination, see routes that include verified safe points, ask for guidance by voice, and report suspicious situations without leaving the safety flow.

## In scope

- Destination search and selection in the Map tab.
- Real walking-route requests with a clear loading, success, and fallback state.
- Route display with destination, current location, alternatives when available, safe points, distance, ETA, and safety evidence.
- Night mode that combines area-level nighttime-light data with local evidence and safe-point availability.
- Conservative behavior when route, lighting, or safe-point confidence is low.
- A Sargalay-backed JARVIS assistant that can answer route and safe-point questions, accept suspicious-case reports, and interrupt spoken guidance when the user speaks.
- API-key protection, request limits, transcript minimization, and an offline SOS path that does not depend on the assistant.

## Existing foundation

- Flutter Android/web app with offline-first SOS, carrier SMS failover, bilingual UI, fake call, evidence vault, Reach-Safe timer, and incident history.
- Separate Map tab with MapLibre rendering, an OpenStreetMap-compatible style, curated Yangon demo safe points, and a route-service abstraction.
- Route-service fallback that keeps the demo usable when no live endpoint is configured.

## Proposed user flow

```text
Map tab → search destination → choose place → choose route
        → inspect route, safe points, night confidence, and warnings
        → start guidance → voice/text JARVIS assistance → SOS always available
```

### Destination search

The Map tab gets a search field with recent destinations, a map pick action, and a clear destination card. Search results must be geocoded by a provider that permits the intended use; the app should not depend on scraping the public OpenStreetMap website.

### Route behavior

The app requests walking routes from the backend and renders the returned geometry. The backend adds SafeReach evidence to each route segment. “Safest” means highest confidence from the available evidence, not a guarantee of personal safety. When evidence is weak, the app shows ordinary walking guidance, a prominent low-confidence warning, and the nearest verified safe point.

**Hackathon provider:** Geoapify will provide first-pilot geocoding and walking routes. Its free plan currently does not require a credit card and covers geocoding, routing, places, and map services. It reports a 3,000-credit daily free quota and supports MapLibre/OpenStreetMap-compatible use with attribution. The route adapter remains provider-neutral so it can move to self-hosted Valhalla later. [Geoapify setup](https://www.geoapify.com/get-started-with-maps-api/), [Geoapify routing](https://www.geoapify.com/routing-api/)

### Night behavior

Night mode activates from local sunset time or a manual toggle. NASA Black Marble / VIIRS can provide a coarse area-level lighting prior, but it cannot prove that a particular sidewalk or lamp is lit. The score must combine this prior with OSM features, verified safe-point hours, local observations, incident reports, and freshness; stale or missing evidence lowers confidence.

### JARVIS behavior

The assistant has a narrow safety tool set: get current route state, find nearby verified safe points, explain route confidence, start rerouting, report a suspicious case, and trigger or expose SOS actions. It must not invent safe places, silently change the destination, or claim certainty. Every spoken response has a short version suitable for a stressful situation.

Sargalay is an OpenAI-compatible gateway at `https://api.sargalay.com/v1`, so the key belongs on the backend, never in the Flutter bundle. A small, fast model is preferred for short commands; the exact model should be selected from the account’s current catalog and budget rather than hard-coded from a stale price list. [Sargalay](https://www.sargalay.com/)

### Assistant model

**Fast model with a strict response budget:** use the current Sargalay DeepSeek Flash variant as the default if it is available in the account catalog. Keep the model allow-list and model ID configurable, cap spoken responses to short outputs, and route safety actions through explicit tools instead of asking the model to generate long explanations. This keeps token use low without making the model responsible for route facts.

## Settled decisions

### Voice activation and interruption

The assistant can be designed as one of these modes:

1. **Push-to-talk with interruption** — the first pilot uses a visible microphone button. The user taps or holds it to speak, and a new utterance cancels the current response before the next request is handled.
2. **Wake word plus active session** — hands-free during a route, but requires a wake-word engine, microphone permission, battery use, and clear listening indicators.
3. **Continuous listening** — most JARVIS-like, but highest privacy, battery, and false-trigger risk; not recommended for the first pilot.

### Night data

**Precomputed Yangon lighting layer:** the backend will preprocess NASA VIIRS / Black Marble into a dated grid and sample it along route segments. The UI will combine that signal with local evidence and safe-point availability, show freshness, and lower confidence when data is stale or missing.

### Destination scope

**Yangon only:** the first pilot will search and route within Yangon so every destination can be evaluated against the pilot’s curated safe-point and night-evidence coverage.

### Suspicious-case reports

**Local-first with optional consented upload:** the phone saves the report and supporting evidence immediately. The user can then choose to upload an anonymized report for review; the assistant never uploads raw audio or precise location silently.

### Voice language

**English voice with bilingual text:** the first pilot speaks English for predictable speech recognition and text-to-speech behavior, while all assistant status, route explanations, and report confirmations remain available in English and Burmese.

## Open questions

## Implementation phases

### Phase 1 — Map foundation

- Add a small backend that stores the Geoapify key and exposes normalized search and walking-route endpoints.
- Replace the demo-only MapLibre state with live Geoapify search and route responses while retaining the demo fallback.
- Add destination search, Yangon boundary validation, recent destinations, selection, loading/error states, and route fitting.
- Render route alternatives, safe-point markers, route distance/ETA, provider attribution, and the existing SOS action.

### Phase 2 — Yangon safety data

- Define safe-point and route-segment schemas with verification, opening hours, evidence source, and freshness metadata.
- Seed and manually verify a small Yangon dataset.
- Add conservative route scoring and reasons that the UI can explain.

### Phase 3 — Night guidance

- Add sunset-based mode and manual override.
- Build a repeatable backend job that preprocesses VIIRS/Black Marble into a dated Yangon grid rather than querying satellite data in the mobile client.
- Blend lighting with safe-point hours, local evidence, and freshness.
- Test false reassurance and stale-data behavior before enabling stronger night recommendations.

### Phase 4 — JARVIS pilot

- Add a backend assistant endpoint with Sargalay credentials, configurable DeepSeek Flash model, model allow-list, short context window, and usage limits.
- Add speech-to-text, text-to-speech, push-to-talk, interruption/cancellation, and a visible listening state.
- Expose only route and safety tools; log structured events without retaining raw audio by default.
- Add bilingual response policy, English speech output, local-first suspicious reports, consented upload, and emergency escalation rules.

### Done criteria

- A user can search for a Yangon destination, select it, see a real walking route, and understand whether the route is live, cached, or demo fallback.
- Night mode changes the confidence and explanation using dated evidence, never a satellite pixel alone.
- A user can ask for the nearest verified safe point or report suspicion while guidance is speaking; the current response stops and the new request is handled.
- The Sargalay key is absent from the APK, web bundle, logs, and crash reports.
- SOS remains available if the map, route backend, speech services, or AI provider fail.
