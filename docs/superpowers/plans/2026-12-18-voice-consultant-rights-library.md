# Voice Consultant and Safety Library Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a voice-capable, interruptible SafeReach consultant that answers from approved SafeReach data, plus a searchable library teaching users about rights, applicable laws, and practical precautions.

**Architecture:** Keep the existing Flutter voice entry point and route context, but move assistant behavior behind a structured backend contract. The backend will retrieve only approved, versioned library entries and current route/safe-point facts, then ask the model for a concise answer with citations and an explicit uncertainty state. The library itself is a deterministic Flutter feature backed by local JSON/assets first, with an optional backend refresh path later; it must remain usable when AI or network services are unavailable.

**Tech Stack:** Flutter/Dart, `speech_to_text`, `flutter_tts`, existing `http` client, Node.js HTTP backend, Sargalay OpenAI-compatible chat endpoint, JSON content records, Flutter widget/service tests.

**Spec:** `planning/safereach-map-night-jarvis-brief.md` plus the requirements in this plan for the rights/law/precautions library.

## Global Constraints

- The first pilot remains Yangon-only, with English voice output and English/Burmese text.
- The assistant must use only supplied route, safe-point, report, and approved library facts; it must not invent laws, places, or safety guarantees.
- Legal information is educational, jurisdiction- and date-scoped, not legal advice; every legal entry shows jurisdiction, effective/review date, source, and a verification status.
- SOS, Call, cached route data, and cached library content must work when the assistant, speech services, or network fail.
- Raw audio is not uploaded or retained by default; transcripts are minimized and backend logs must not contain precise location or full sensitive narratives.
- The Sargalay key stays server-side; assistant model IDs remain configurable and allow-listed.
- Any in-progress TTS response must stop immediately when a new user utterance begins.

## Review Focus

- An assistant question with no matching approved fact returns a clear limitation and a safe next step instead of a confident answer; cover in `test/assistant_service_test.dart` and backend contract tests.
- A legal entry outside its jurisdiction or past its review date is visibly marked and excluded from authoritative answers; cover in `test/safety_library_service_test.dart`.
- A user interrupting spoken output cancels TTS and accepts the new utterance; cover in `test/voice_consultant_controller_test.dart`.
- Missing network/model/speech permissions leave SOS and cached library content available; cover in widget tests and service fallback tests.
- Burmese text, long titles, empty searches, and zero-result categories remain readable and actionable; cover in library widget tests.

## File Map

- Create `assets/content/safety_library.json`: versioned English/Burmese educational entries and source metadata.
- Modify `pubspec.yaml`: register the content asset if not already covered by an asset directory.
- Create `lib/models/safety_library_entry.dart`: typed entry, section, source, jurisdiction, review metadata, and serialization.
- Create `lib/services/safety_library_service.dart`: load, validate, search, filter, and retrieve entries from the bundled dataset.
- Create `lib/screens/safety_library_screen.dart`: category browse, search, entry detail, source/disclaimer display, and bilingual text.
- Create `lib/widgets/library_entry_card.dart`: reusable list/result presentation.
- Modify `lib/main.dart`: expose the library from the primary navigation and preserve existing SOS affordances.
- Create `lib/services/voice_consultant_controller.dart`: voice-session state machine, cancellation tokens, interruption, TTS lifecycle, and injectable adapters.
- Modify `lib/services/assistant_service.dart`: send structured context, receive answer plus citations/actions/limitations, and cancel stale requests.
- Modify `lib/screens/safe_route_screen.dart`: use the controller and render listening/thinking/speaking/interrupted/error states.
- Modify `backend/server.mjs`: validate assistant input, retrieve approved library context, enforce response limits/rate limits, and return structured answers.
- Create `backend/content/safety-library.json` or a documented server-side mirror only if backend retrieval cannot use the bundled approved records safely; keep one canonical content format.
- Create `test/safety_library_service_test.dart`, `test/library_widget_test.dart`, `test/voice_consultant_controller_test.dart`, and extend `test/assistant_service_test.dart`.
- Create `backend/test/assistant-contract.test.mjs` and `backend/test/library-grounding.test.mjs` if the Node test runner is added.

### Task 1: Define and validate the educational content contract

**Files:**
- Create: `assets/content/safety_library.json`
- Create: `lib/models/safety_library_entry.dart`
- Modify: `pubspec.yaml`
- Test: `test/safety_library_service_test.dart`

**Interfaces:**
- Produces `SafetyLibraryEntry.fromJson(Map<String, dynamic>)`, `SafetyLibraryEntry.toJson()`, and immutable fields: `id`, `category`, `titleEn`, `titleMy`, `summaryEn`, `summaryMy`, `bodyEn`, `bodyMy`, `jurisdiction`, `sourceName`, `sourceUrl`, `effectiveDate`, `reviewedAt`, `status`, and `tags`.

- [ ] **Step 1: Write failing parsing tests** for a valid rights, law, and precautions record; assert dates, bilingual fields, source, and status are retained.
- [ ] **Step 2: Add rejection tests** for missing source metadata, unsupported status, empty bilingual copy, malformed dates, and duplicate IDs.
- [ ] **Step 3: Implement the typed model and asset registration** with strict validation at load time. Use `educational`, `verified`, and `needs-review` statuses; do not silently accept malformed legal content.
- [ ] **Step 4: Seed a small pilot dataset** with clearly labeled educational topics and citations. Content must be reviewed by an appropriate local legal/safety reviewer before being presented as verified; placeholder copy must be marked `needs-review`.
- [ ] **Step 5: Run `flutter test test/safety_library_service_test.dart`** and confirm valid records pass and invalid records fail deterministically.
- [ ] **Step 6: Commit** with `add safety library content contract`.

### Task 2: Build the offline-first library service and UI

**Files:**
- Create: `lib/services/safety_library_service.dart`
- Create: `lib/screens/safety_library_screen.dart`
- Create: `lib/widgets/library_entry_card.dart`
- Modify: `lib/main.dart`
- Test: `test/library_widget_test.dart`

**Interfaces:**
- `SafetyLibraryService.load() -> Future<void>`
- `SafetyLibraryService.search(String query, {String? category, String language = 'en'}) -> List<SafetyLibraryEntry>`
- `SafetyLibraryService.byId(String id) -> SafetyLibraryEntry?`
- `SafetyLibraryScreen` accepts an injectable `SafetyLibraryService` and an `onSos` callback.

- [ ] **Step 1: Write widget/service tests** for category filtering, case-insensitive title/tag search, empty results, Burmese display, source/date/disclaimer display, and retained SOS access.
- [ ] **Step 2: Implement asset loading and indexing** so the service loads once, rejects duplicate IDs, and returns deterministic results without network access.
- [ ] **Step 3: Implement the library screen** with categories `Rights`, `Laws & reporting`, and `Precautions`; show a clear “educational information, not legal advice” label on list and detail views.
- [ ] **Step 4: Add bilingual presentation** using the app’s existing language state or a local library language toggle; never hide the source or review state when Burmese is selected.
- [ ] **Step 5: Add the library entry point** to the primary app navigation/home flow without changing the SOS interaction.
- [ ] **Step 6: Run `flutter test test/library_widget_test.dart`** and confirm the screen renders with a fake service and no network.
- [ ] **Step 7: Commit** with `add offline safety education library`.

### Task 3: Define the grounded assistant contract and backend safeguards

**Files:**
- Modify: `lib/services/assistant_service.dart`
- Modify: `backend/server.mjs`
- Create: `test/assistant_service_test.dart`
- Create: `backend/test/assistant-contract.test.mjs`

**Interfaces:**
- `AssistantRequest` contains `transcript`, `routeFacts`, `safePoints`, `libraryEntryIds`, `language`, and `sessionId`.
- `AssistantResponse` contains `text`, `spokenText`, `citations`, `suggestedAction`, `confidence`, and `limitation`.
- `AssistantService.ask(AssistantRequest request) -> Future<AssistantResponse>`; stale requests are suppressed by the controller’s request-generation token, and the implementation must close/replace its injectable HTTP client when transport cancellation is required.

- [ ] **Step 1: Write client contract tests** for structured success, citations, limitation responses, malformed responses, non-2xx errors, and cancellation/stale-response suppression.
- [ ] **Step 2: Write backend contract tests** for missing transcript, oversized context, unknown library IDs, prompt injection inside user text, and a valid grounded request.
- [ ] **Step 3: Implement backend context assembly** from validated route facts and approved library records only. Pass source IDs and jurisdiction/review metadata to the model, not arbitrary client-supplied legal prose.
- [ ] **Step 4: Implement the narrow response schema** and conservative system policy: answer only from context, state when facts are missing, cite library entries, recommend SOS/Call for immediate danger, and never claim a route/place is safe with certainty.
- [ ] **Step 5: Add bounded request size, per-session rate limiting, short timeouts, model allow-listing, and structured redacted logging.** Do not log raw audio, precise coordinates, or full reports.
- [ ] **Step 6: Run Flutter and Node contract tests** and confirm unknown/expired/unverified entries cannot become authoritative citations.
- [ ] **Step 7: Commit** with `ground assistant answers in approved facts`.

### Task 4: Add interruptible voice-consultant state management

**Files:**
- Create: `lib/services/voice_consultant_controller.dart`
- Test: `test/voice_consultant_controller_test.dart`

**Interfaces:**
- State enum: `idle`, `listening`, `thinking`, `speaking`, `interrupted`, `error`.
- `VoiceConsultantController.startListening()`, `stopListening()`, `submitTranscript(String)`, `interrupt()`, and `dispose()`.
- Inject `SpeechRecognizerAdapter`, `SpeechSynthesizerAdapter`, and `AssistantGateway` so tests do not require microphone, platform TTS, or network access.

- [ ] **Step 1: Write state-machine tests** for start/stop listening, final transcript submission, thinking-to-speaking, permission failure, backend failure, and disposal.
- [ ] **Step 2: Write the interruption test**: while `speaking`, a new listening event stops TTS, invalidates the prior request/response, enters `listening`, and only the newest answer may be spoken.
- [ ] **Step 3: Implement cancellation-safe request generations** so late HTTP responses cannot overwrite a newer state; stop TTS before every new utterance.
- [ ] **Step 4: Implement short spoken output selection** using `spokenText`, while keeping the fuller cited response for on-screen display.
- [ ] **Step 5: Run `flutter test test/voice_consultant_controller_test.dart`** and confirm all transitions are deterministic.
- [ ] **Step 6: Commit** with `add interruptible voice consultant controller`.

### Task 5: Integrate the consultant into route guidance

**Files:**
- Modify: `lib/screens/safe_route_screen.dart`
- Modify: `lib/services/assistant_service.dart`
- Test: `test/widget_test.dart` or a new `test/safe_route_voice_widget_test.dart`

- [ ] **Step 1: Write widget tests** for visible listening/thinking/speaking/interrupted states, suggested-question chips, citations/limitations, and SOS availability during each state.
- [ ] **Step 2: Replace the screen’s ad-hoc speech/TTS fields** with `VoiceConsultantController`, passing current route facts, safe points, selected language, and selected library context.
- [ ] **Step 3: Add suggested questions** such as “Where is the nearest verified safe point?”, “Why was this route selected?”, “What should I do if someone is following me?”, and “What are my reporting options?” These are prompts, not authoritative answers.
- [ ] **Step 4: Add an explicit interrupt affordance and listening indicator**; tapping the microphone while speaking must cancel speech and begin capture. Keep SOS/Call actions independently tappable.
- [ ] **Step 5: Render citations and a “not enough verified information” limitation** for legal or route questions the backend cannot ground.
- [ ] **Step 6: Run targeted widget tests and `flutter analyze`**.
- [ ] **Step 7: Commit** with `integrate grounded voice guidance`.

### Task 6: Connect library questions without turning the library into a chatbot

**Files:**
- Modify: `lib/screens/safety_library_screen.dart`
- Modify: `lib/services/voice_consultant_controller.dart`
- Test: `test/library_widget_test.dart`

- [ ] **Step 1: Write tests** that selecting “Ask about this” passes only the selected entry ID and current language to the assistant, while the entry’s source remains visible.
- [ ] **Step 2: Add per-entry suggested questions** for comprehension, reporting steps, and precautions; do not add a free-form “legal advice” promise.
- [ ] **Step 3: Implement the handoff** from library detail to the consultant with the selected entry pinned as context and a back path to the same entry.
- [ ] **Step 4: Show the assistant’s citations and limitation beside the library source metadata** so generated text cannot be mistaken for a new law or policy.
- [ ] **Step 5: Run `flutter test test/library_widget_test.dart`**.
- [ ] **Step 6: Commit** with `connect library explanations to consultant`.

### Task 7: Permissions, privacy, fallback, and release verification

**Files:**
- Modify: `android/app/src/main/AndroidManifest.xml`
- Modify: `README.md`
- Modify: `backend/server.mjs`
- Test: `test/widget_test.dart`, `test/assistant_service_test.dart`

- [ ] **Step 1: Add/verify Android microphone permission rationale** and confirm the app does not start listening without a visible user action and indicator.
- [ ] **Step 2: Add fallback tests** proving that assistant failure leaves cached library content, route facts, and SOS/Call controls usable.
- [ ] **Step 3: Add backend configuration documentation** for Sargalay key/model allow-list, request limits, content review workflow, and no-key local/demo behavior.
- [ ] **Step 4: Add a content review checklist** to `README.md`: source URL, jurisdiction, effective date, reviewer, review date, translation review, expiry/recheck owner, and escalation path.
- [ ] **Step 5: Run `flutter test`, `flutter analyze`, and the backend test suite.** Manually verify: speak over TTS, deny microphone permission, disable network, query an unverified law, switch English/Burmese, and trigger SOS from both the route and library screens.
- [ ] **Step 6: Commit** with `verify voice library safety fallbacks`.

## Delivery Order

Ship Tasks 1–2 first so the library is useful without AI. Then ship Tasks 3–5 for the grounded consultant and interruption behavior. Task 6 improves discoverability; Task 7 is the release gate. Do not enable legal answers from model memory before Task 3’s grounding and citation tests pass.

## Acceptance Criteria

- A user can browse and search rights, laws/reporting, and precautions offline, in English or Burmese, with source and review metadata visible.
- A user can ask a suggested or free-form question by voice or text while viewing a route or library entry.
- Speaking during TTS stops the current answer and the new question becomes the only active request.
- Answers cite approved content and current route/safe-point facts, state limitations, and avoid safety/legal certainty.
- Missing permissions, backend failure, stale content, or no network do not remove SOS, Call, cached route data, or the educational library.
- No API key or raw audio appears in the Flutter bundle, logs, crash reports, or client-visible prompts.
