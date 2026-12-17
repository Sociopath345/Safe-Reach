# SafeReach Safe Routing

SafeReach should guide a person to a nearby safe destination through a route that balances travel time with evidence about lighting, public activity, trusted places, and emergency access. Night mode should use satellite-derived night-light data as one signal, while the route decision remains transparent and conservative when data is missing or stale.

## In scope

- **Fast route guidance.** Show a live map, route alternatives, travel time, distance, and turn-by-turn navigation.
- **Safety-aware route ranking.** Score route segments using available safety signals and explain why the selected route was chosen.
- **Night mode.** Prefer routes with stronger lighting evidence and nearby safe points after sunset.
- **Safe points.** Represent verified destinations such as police stations, hospitals, staffed transport hubs, pharmacies, shelters, and trusted businesses.
- **Offline fallback.** Preserve the existing offline SOS behavior and show the last known route data when network access is weak.
- **Burmese and English presentation.** Keep the current bilingual product identity and emergency interaction.

## Settled pilot

- **Geography:** Yangon, Myanmar.
- **Travel mode:** Walking.
- **Pilot goal:** Help a person reach a chosen destination or a nearby verified safe point at night using a route that balances walking time with lighting evidence and safe-point access.
- **Safety priority:** Use a balanced score across lighting, staffed safe points, pedestrian quality, public activity, and data freshness.

## Proposed technical shape

The map provider supplies roads, route geometry, travel time, and navigation instructions. SafeReach adds a separate safety scoring service that samples route segments and combines lighting, safe-point proximity, road context, time of day, and freshness. The UI presents the fastest route and the safest practical alternative with the reasons for the recommendation.

```text
User destination
      |
      v
Routing provider ---- road geometry, ETA, instructions
      |
      +---- Safe point database
      |
      +---- Night-light and local context signals
      v
Safety scoring layer ---- route score + reasons + confidence
      |
      v
SafeReach map ---- selected route, alternatives, safe points, SOS action
```

## Research findings

MapLibre with OpenStreetMap-compatible tiles is the selected no-card map foundation for the Yangon walking pilot. MapLibre does not require a key of its own, supports Android and web, and can render a provider style or self-hosted tiles. OpenStreetMap tiles require visible attribution, caching, and respectful usage; the public tile server is not a production SLA. [MapLibre Flutter](https://maplibre.org/flutter-maplibre/), [OSM tile policy](https://operations.osmfoundation.org/policies/tiles/)

Mapbox Directions is a credible alternative with a walking profile, turn-by-turn steps, and route annotations. Its documented alternatives support is aimed at driving and cycling, so it is less direct for comparing several pedestrian routes in this pilot. [Mapbox Directions API](https://docs.mapbox.com/api/navigation/directions/)

NASA Black Marble VIIRS data should be a background lighting signal. The daily VNP46A2 product and monthly VNP46A3 product are corrected nighttime-light datasets, but their grid is too coarse to prove that an individual sidewalk or street lamp is illuminated. SafeReach should combine the signal with OpenStreetMap features, verified safe points, local reports, and freshness metadata. [NASA Black Marble products](https://viirsland.gsfc.nasa.gov/Products/NASA/BlackMarble.html)

## Proposed first architecture

- **Map and route provider:** MapLibre Flutter for rendering, OpenStreetMap-compatible tiles, and an OSRM/Valhalla-compatible walking endpoint. Keep provider credentials server-side when the selected tile or routing host requires them.
- **Route candidates:** Request the fastest walking route and alternatives. If alternatives are unavailable, generate candidates through nearby verified safe points and compare them with a route matrix.
- **Safety score:** Score route segments from 0 to 100 using a balanced model. Start with lighting evidence at 35%, staffed safe-point access at 30%, pedestrian path quality at 15%, public activity and opening hours at 10%, and data freshness and confidence at 10%. Show the score as confidence and reasons, not as a guarantee.
- **Night mode:** Activate from sunset or a user toggle. Increase the weight of lighting and staffed safe points, reduce tolerance for low-confidence segments, and offer the nearest suitable safe point when the destination route is weak.
- **Safe-point verification:** Start with a curated Yangon dataset seeded from public map data and directories, then manually verify each point. Store category, opening hours, verification date, evidence source, and review status. Community submissions remain in a review queue until verified.
- **Failure behavior:** If route data, lighting data, or safe-point data is stale, show ordinary walking directions with a clear low-confidence warning. Recommend the nearest verified safe point when possible and keep Call and SOS actions prominent.

## Pilot acceptance evidence

- Compare fastest and safety-ranked walking routes across a small set of Yangon destinations during daylight and night hours.
- Walk selected routes with local participants and record sidewalk continuity, lighting observations, safe-point visibility, route completion, ETA error, and battery/network cost.
- Measure whether users understand the reasons and confidence shown by the app.
- Treat false reassurance as a release-blocking issue. The app must never label a route “safe” solely because a satellite pixel is bright.

## Research to complete

- Compare OSRM, Valhalla, and hosted OpenStreetMap-based routing for Flutter, pricing, offline support, and route-leg metadata.
- Verify which NASA or NOAA night-light datasets are suitable for route scoring, their spatial and temporal resolution, and their usage terms.
- Identify a source for safe-point places and a process for verification, expiry, and community reporting.
- Define a pilot measurement set covering ETA, route completion, safe-point proximity, lighting confidence, false reassurance, and battery/network cost.

## Deferred

- Real-time incident prediction from social media or police feeds.
- Automatic claims that a route is safe without showing confidence and evidence.
- Replacing the existing SOS SMS and carrier failover flow.

## Implementation plan

### Phase 0 — Provider and security setup

- Select an OpenStreetMap-compatible tile style and routing endpoint; document attribution and usage limits.
- Create a backend route endpoint if the selected routing host requires credentials or custom safety scoring.
- Add quota limits, request logging without precise long-term location retention, and a clear cost ceiling.

**Done when:** a development build can request one walking route from a backend endpoint, and invalid or missing credentials produce an understandable in-app error.

### Phase 1 — Map and route foundation

- Add a dedicated Flutter map screen that requests origin and destination permissions only when needed.
- Render the fastest walking route, route alternatives when returned, current position, destination, and verified safe-point markers.
- Show distance, ETA, route quality, and the selected routing provider’s pedestrian-data warning.
- Keep the existing SOS action visible from the map screen.

**Done when:** a tester can choose a Yangon destination, see a walking route, follow the route summary, and trigger SOS without leaving the map flow.

### Phase 2 — Curated safe-point dataset

- Define a safe-point schema with coordinates, category, name, hours, verification status, verification date, evidence source, and review notes.
- Seed a small Yangon pilot area from public sources.
- Manually verify each point and remove closed, duplicated, inaccessible, or uncertain points.
- Add an internal import and review format before exposing community submissions.

**Done when:** the pilot area contains a reviewed set of safe points and every displayed point has a visible freshness state.

### Phase 3 — Safety scoring service

- Split each candidate route into segments.
- Calculate the balanced score using the settled weights.
- Attach reasons to each score, such as “near verified pharmacy” or “low lighting confidence.”
- Return score, confidence, evidence timestamps, and a fallback reason from the backend.

**Done when:** two candidate routes can be ranked deterministically from the same evidence, and the UI can explain the result in English and Burmese.

### Phase 4 — Night mode and lighting data

- Add sunset-based activation with a manual override.
- Ingest NASA Black Marble daily or monthly data into a backend geospatial layer.
- Combine the satellite baseline with local lighting observations and safe-point hours.
- Reduce confidence when the lighting observation is stale, cloud-affected, or too coarse for the route segment.

**Done when:** the same route can show different evidence and confidence in day and night modes without claiming that satellite brightness proves safety.

### Phase 5 — Conservative fallback and offline continuity

- Cache the last successful route summary and verified safe points with timestamps.
- Display ordinary walking directions when safety evidence is incomplete.
- Show the nearest verified safe point when the destination route has low confidence.
- Keep the current SMS, carrier failover, Call Now, and stealth flows available at every stage.

**Done when:** loss of data leaves the user with an honest route state, a useful safe-point option when cached, and the existing SOS path.

### Phase 6 — Yangon field validation

- Test daylight and night routes across a small set of Yangon destinations.
- Compare fastest and safety-ranked routes with observed lighting, sidewalk continuity, safe-point availability, ETA, battery use, and network use.
- Test Burmese and English comprehension with participants.
- Block release on false reassurance, stale safe points, unsafe turn instructions, or unclear confidence states.

**Done when:** the pilot evidence supports route quality, safety-score comprehension, and reliable SOS access under weak connectivity.

### First implementation slice

Start with Phase 0 and the smallest part of Phase 1: a backend route request, a MapLibre screen, one walking route, one destination, and the existing SOS button. This validates Yangon map coverage, tile/routing usage limits, map rendering, and the user flow before building the safety model.
