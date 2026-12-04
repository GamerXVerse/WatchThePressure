# Task 4 implementation and validation

Implemented October 2, 2026. Tasks 1–3 authentication, onboarding, profile/device
services and MeasurementSource remain in place. No Task 5 work was begun.

## Implemented behavior

1. **Persistence:** MeasurementService implements save, fetch-all, fetch-latest,
   and observation. Transactions create immutable observations, assign Firestore
   server createdAt, confirm through server readback, and make identical retries
   idempotent. A conflicting ID cannot overwrite a stored observation.
2. **Path:** one default database, `users/{Firebase Auth UID}/measurements/{measurementId}`.
   Views supply no arbitrary user IDs and perform no Firestore operations.
3. **Observation:** one account-owned listener shared by Dashboard and History,
   newest-first acquisition ordering, metadata updates, explicit cache/pending/invalid
   states. Cancellation, account exit, retry and owner release remove listeners.
   Late completions are guarded by account session tokens.
4. **Dashboard:** Generate Test Measurement captures exactly one synthetic sample,
   registers `development-simulator` under the current user's devices if absent,
   then saves. Failed saves retain the exact sample for retry. Successful writes
   update both screens through the feed. Latest observation, all available metrics,
   units, timestamp, quality, simulated/source context, device record status and
   recent five records are displayed. Record status does not indicate connectivity.
5. **History:** all observed records newest first, with generic metric summaries
   and details. Loading, confirmed empty, error and cache states are distinct.
6. **Chart:** native Swift Charts over the latest 100 observations; selectable
   metric/unit pairs; missing/nonfinite values filtered; different units and sources
   separated. No medical ranges or risk thresholds.
7. **Risk:** “Risk analysis pending research validation”; no scores or assessments.
8. **Guidance:** informational tab and dashboard placeholder: “Available after
   validated risk analysis is configured.” No recommendations or backend.

## Flexible storage contract and limits

Measurement remains `[String: MetricValue]`; no fixed physiological field schema
was introduced. Storage includes a `metricKeys` list matching the metrics map so
Security Rules can explicitly validate every nested value. Version 1 supports
1–8 arbitrary named metrics per record. The bound keeps the complete validation
within Firestore's expression budget; tests of larger fully validated payloads hit
that limit. It is a technical storage limit, not a research feature selection.
Identifiers use ASCII letter-first names with letters/digits/underscore, up to 64
characters; units are nonblank, up to 32 characters (client conservatively uses
UTF-8 bytes); values must be finite. No physiological numeric limits exist.
Additional groups, waveforms/time series or larger payloads need a versioned
research-driven storage/rules update. They were not invented in this task.

Rules permit owner reads and validated creation only. Profile and source-matching
owned device must exist. Server ingestion timestamps are required; updates/deletes,
extra risk fields, cross-user access and anonymous access are denied. RiskAssessment
client writes remain denied. Existing profile/device protections remain intact.

## Files

Created:

- `WatchThePressure/Services/MeasurementService.swift`
- `WatchThePressure/Services/MeasurementValidation.swift`
- `WatchThePressure/Features/Application/AccountHomeView.swift`
- `WatchThePressure/Features/Dashboard/DashboardViewModel.swift`
- `WatchThePressure/Features/Dashboard/DashboardView.swift`
- `WatchThePressure/Features/Dashboard/MeasurementSummaryView.swift`
- `WatchThePressure/Features/Dashboard/MetricChartView.swift`
- `WatchThePressure/Features/History/MeasurementHistoryView.swift`
- `WatchThePressure/Features/Guidance/GuidancePlaceholderView.swift`
- `WatchThePressureTests/DashboardTests.swift`
- `docs/TASK4_VALIDATION.md`

Updated dependency injection in AppDelegate, ContentView and AccountRootView;
converted the existing saved-profile placeholder into the Profile tab while
retaining its separate local simulator. Updated firestore.rules, rules.test.mjs,
FirestoreIntegrationTests.swift and ARCHITECTURE.md. The Measurement model, source
protocol, simulator, authentication and onboarding implementations were not rewritten.
No dependency upgrades or Firebase plist changes were made.

## Executed verification

- **44 Swift tests passed**, including the opted-in real Firebase Apple SDK integration.
  This includes 11 dashboard/lifecycle/chart/storage tests, 13 Task 3 source tests,
  19 previous unit tests, and one extended integration test.
- **13 Firebase emulator rule tests passed**, including existing profile/device/risk
  protections and new ownership/schema/immutability checks. All eight arbitrary
  metric slots were tested, including malformed last-slot values and oversized maps.
- Integration used local Auth and Firestore emulators with the demo project. It
  exercised signup/UID, onboarding/profile, device creation, the actual dashboard
  generate/save action with a custom research metric, server document readback,
  live updates, repeated generation, ordering, stable retry, collision rejection,
  logout access rejection, offline cache and server-read errors, and fresh SDK app
  restoration of the Keychain user/profile and existing measurement history.
- Unit tests verify one listener across repeated start, removal on retry/stop/release,
  exact sample retry, duplicate submit protection, stale save completion rejection,
  wrong-owner feed rejection, load/generation failures, cache state, generic chart
  behavior and storage sanity validation without clinical thresholds.

Final generic iOS device Debug build: **BUILD SUCCEEDED**. No Swift compiler
warnings; the existing AppIntents metadata extraction warning remains unrelated.
Evidence is temporary:

- `/private/tmp/watchthepressure-task4-build.log`
- `/private/tmp/watchthepressure-task4-integration.log`
- Integration log records the full xcresult under `/private/tmp/WatchThePressure-Task1-Build/Logs/Test/`.

Reproduce with `npm run test:ios` in `tests/firestore/`, using Java 21, Node,
Xcode and the installed iPhone 17 Pro iOS 26.5 simulator. Existing Task 2 setup
explains cache/build path environment variables. Standard Xcode tests skip the
emulator integration unless explicitly opted in. The script signs the simulator
app ad hoc for Keychain support. No live Firebase data was written by these tests.

## Manual Firebase actions and verification limits

Publish the updated repository firestore.rules to the intended Firebase project
before testing live measurement saves. Previously deployed Task 2 rules deny
measurement creation. Use Firebase CLI deployment or the console; do not use
unrestricted test-mode rules. Preserve the single default Firestore database,
email/password Auth provider and matching supplied iOS configuration from Tasks 1–2.
No new composite index is needed for the timestamp-ordered per-user query.

After publication, perform the live UI acceptance flow: login/onboard if needed,
generate samples, verify UID-owned documents, inspect Dashboard/History/chart,
terminate and relaunch the app, confirm existing history, try offline state and
logout/account switching. Local tests recreated the SDK app to verify persisted
identity and fresh reads; they did not terminate/relaunch the OS process or automate
SwiftUI taps. Live Firebase, physical-device signing and visual acceptance were
not claimed as verified.

The prototype observes the full history collection. Pagination/retention/query
bounds are required before sustained high-volume collection. Pending failed samples
are transient and clear on account exit; there is no durable offline upload queue.
The local preview simulator stays explicitly separate from the cloud-save action.
No BLE, ML, fake hypertension risk, Groq/LLM calls, or AI recommendations exist.
