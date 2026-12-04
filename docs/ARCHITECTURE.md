# WatchThePressure architecture

This document is the persistent contract for Tasks 1–7. Read it before subsequent
implementation work. Task 1 establishes identity, Firebase startup, root navigation,
and architectural boundaries. Task 2 adds profile-gated onboarding, core data models,
profile/device persistence, and schema-specific security rules. Task 3 adds a
measurement source boundary, manual synthetic generation, and a local development
preview. Task 4 adds immutable measurement persistence, one shared real-time feed,
a functional dashboard/history, metric charts, and informational guidance navigation.
Task 5 prepares analytics/assessment/guidance contracts and tightens client provenance
controls. Task 6 bounds queries/history memory, verifies lifecycle and account
isolation, and adds emulator-only UI acceptance coverage. No ML model or remote
guidance implementation exists. Task 7 refines the native UI and navigation without
changing those service, model, persistence, or security contracts.

## Project inspection and Task 1 baseline

The original project contained two Swift files: `WatchThePressureApp` (SwiftUI
`@main`) and a Hello World `ContentView`. There were no existing models, services,
view models, authentication, or navigation. Assets and the supplied Firebase plist
are preserved. Xcode uses a filesystem-synchronized source group, so new files
under `WatchThePressure/` automatically belong to the app target.

Firebase iOS SDK 12.19.2 was already resolved by SPM, but no package products were
linked to the target. Task 1 links FirebaseCore, FirebaseAuth, and FirebaseFirestore
without upgrading dependencies. The original starter supported iOS, macOS, and
visionOS; the target now supports iPhone/iPad to match the intended iOS app and
UIApplicationDelegateAdaptor lifecycle. The existing iOS 26.5 minimum is retained.

## Non-negotiable project invariants

1. Swift and SwiftUI are the primary client technologies.
2. Firebase Authentication owns user identity; initially use email/password.
3. Cloud Firestore owns current cloud persistence.
4. Firebase Authentication UID is the document identity: `users/{uid}`.
5. Use one Firestore database: the project's `(default)` database, not one per user.
6. Hardware will eventually communicate through BLE or another protocol finalized
   by the engineering team. Hardware, firmware, and protocol validation belong to
   that team.
7. Real BLE is not implemented yet.
8. Development measurements will come from a simulated source, explicitly marked
   as simulated. Task 3 implements the simulator; real hardware remains deferred.
9. Measurement contracts must support changing physiological metrics and retain
   units, source/provenance, timestamps, and schema versions as appropriate.
10. Final physiological metrics have not been determined. Do not invent signals,
    physiological features, medical thresholds, or hypertension classifications.
11. No clinical ML model is enabled. The offline XGBoost research preview only
    reproduces dataset categories for simulated readings; no diagnostic claims.
12. Choose an ML architecture only after the research team establishes reliable
    inputs, preprocessing, labels, training data, and validation methodology.
13. CNN, GNN, transformer, classical ML, hybrids, and other justified approaches
    are possible future options. None is selected.
14. Future validated analytics/ML generates a structured `RiskAssessment`.
15. Future conversational health guidance consumes structured `RiskAssessment`
    information and validated trend context.
16. The LLM and the ML risk evaluator are separate systems.
17. The LLM must never independently determine hypertension risk from raw sensor
    measurements, originate a risk score, override ML, or invent medical results.
18. Future guidance may explain assessments and trends, answer result questions,
    and offer evidence-based general preventative guidance, questions for a
    clinician, and appropriate follow-up suggestions. General lifestyle topics may
    include physical activity, dietary patterns, sodium awareness, sleep, stress,
    weight management, and avoiding tobacco. It must not prescribe medication,
    advise starting/stopping/changing medication, or act as emergency diagnosis.
19. Private LLM/API credentials must never exist in the iOS application.
20. Groq or any other future LLM provider is called only through a secure backend.
21. Google Cloud Secret Manager or equivalent server-side secret storage holds
    private credentials; never ship service-account keys or private server tokens.
22. SwiftUI views contain no raw Firestore query logic. Services own SDK access;
    view models own presentation state and call injected service interfaces.
23. User A must never read User B's private health data. Server-enforced ownership
    rules are required; client filtering alone is insufficient.
24. This is a prototype; it must not make unsupported diagnostic-accuracy claims.
25. BLE, analytics/ML, and guidance must be insertable without rewriting unrelated
    layers. Keep their contracts independent of SwiftUI and vendor SDKs.

## Development pipeline

```text
SimulatedMeasurementSource : MeasurementSource
    ↓
Measurement
    ↓
MeasurementService
    ↓
Cloud Firestore
    ↓
ViewModels
    ↓
SwiftUI UI
```

Task 4 implements the full persistence pipeline above through DashboardViewModel.
Task 3's separate local preview remains available from Profile:

```text
Local simulated development device
    ↓
SimulatedMeasurementSource : OnDemandMeasurementSource : MeasurementSource
    ↓
Measurement / AsyncThrowingStream
    ↓
DevelopmentMeasurementViewModel
    ↓
Local synthetic sample preview
```

Tasks 1–2 authentication, profile onboarding/persistence, and device record services
remain intact. Dashboard generation now persists through MeasurementService;
History and Dashboard consume the same Firestore feed. Never display a synthetic observation as a medical result.

## Future pipeline

```text
Physical Device
    ↓
BLEMeasurementSource : MeasurementSource
    ↓
Measurement
    ↓
Preprocessing / Feature Extraction
    ↓
Future ML Risk Evaluator
    ↓
RiskAssessment
    ├──→ Firestore / ViewModels / UI
    └──→ HealthGuidanceService
                ↓
          Secure backend
                ↓
               LLM
                ↓
       Explanation / Guidance
```

Task 5 prepares a draft RiskAssessment transport contract with optional outputs,
explicit scales, validity, observation references and model provenance. Research
must establish its clinical meaning and final storage schema before enabling it. Keep guidance separate from
assessment generation and persist validated assessments through an appropriate
trusted service. Future assessments should not be writable by the client merely
because the user owns the document.

## Layers and organization

- `App/`: SwiftUI entry and UIKit delegate. Configure Firebase before creating
  dependencies. The application-scoped `AuthService` is shared with the root. A shared
  `UserDataContext` injects the default Firestore instance and current SDK UID into
  `UserService`, `DeviceService`, and `MeasurementService`.
- `Models/`: SDK-independent identity (`AuthUser`, `AuthSession`); future Codable
  persistence models belong here when their fields are known. Task 2 adds Codable
  `UserProfile`, `Device`, and extensible `Measurement` models.
- `Services/`: `AuthService`, the injectable `AuthServicing` boundary, and safe
  authentication error mapping. `UserService` and `DeviceService` wrap
  FirebaseFirestore; `UserDataContext` derives the authenticated UID. Future
  measurement persistence uses `MeasurementService` through `MeasurementServicing`.
- `Analytics/RiskEvaluating.swift`: window-based future evaluator seam and explicit
  unconfigured implementation; no model or preprocessing.
- `Models/RiskAssessment.swift`: future Codable output contract, no risk generation.
- `HealthGuidance/HealthGuidanceProviding.swift`: minimal-context backend interface
  and explicit unconfigured implementation; no network/provider requests.
- `Features/Authentication/`: form view model and SwiftUI login/account creation.
- `Features/Onboarding/`: validated form and profile-routing view model.
- `Features/Application/`: profile-gated account root, four-tab account navigation,
  `ProfileView` for the saved profile and logout, and logout view model.
- `Features/Dashboard/`: account-owned feed view model, generic metric summaries,
  test-save control, and unit-aware Swift Charts.
- `Features/History/`: newest-first history and measurement detail navigation.
- `Features/Device/`: stored development-device presentation and contextual details.
- `Shared/AppDesign.swift`: adaptive brand tokens and reusable metric, loading,
  empty, error, section-heading, signal-quality and sheet controls.
- `Features/Guidance/`: informational placeholder; no recommendations or backend.
- `Features/Development/`: simulator start/stop controls, manual sample generation,
  source-injected view model, and a local metric preview.
- `MeasurementSources/`: source contracts and simulator implementation.
  `MeasurementSources/BLE/README.md` documents the future hardware insertion point.
- `ContentView.swift`: configuration/loading states and session-driven routing.
- `docs/`: persistent architecture, setup, and validation instructions.
- `WatchThePressureTests/`: isolated authentication presentation tests using a fake
  auth dependency, without accessing a real Firebase project.

Add `Analytics/`, `HealthGuidance/`, `Shared/`, or `Future/`
only when actual files belong there. Empty scaffolding and unimplemented frameworks
are unnecessary. Use async/await for asynchronous operations, Codable for future
models where appropriate, and simple MVVM-style dependency injection.

## Firebase startup and authentication

`WatchThePressureApp` attaches `AppDelegate` via `UIApplicationDelegateAdaptor`.
The delegate checks for a readable plist and matching bundle identifier, calls
`FirebaseApp.configure()`, and then creates `AuthService`. A missing or mismatched
plist displays a configuration screen rather than accessing unconfigured Auth.

`AuthService` owns one Firebase authentication state listener and removes it on
deinitialization. It starts in `restoring` until the SDK reports the stored session.
Firebase handles its own persistence; the app never stores plaintext passwords in
Firestore, preferences, files, logs, or a custom session cache. Password fields
exist only transiently in the form and are cleared on completed submissions,
authentication-mode changes, and leaving the form. The email-based account input
uses username AutoFill metadata and an email keyboard. Password uses password for
login and newPassword for signup; its control identity follows mode. Confirmation
retains secure input. A password-first simulator signup regression remains unresolved
as recorded in Task 6 validation; these metadata changes are not a claimed fix.

The listener is the single source of truth for navigation:

```text
restoring → loading
signedOut → Login / Create Account
signedIn(AuthUser) → server profile read
    ├── missing → onboarding → server-confirmed profile → Dashboard
    ├── present → Home / History / Clinics / Profile
    └── failed → error / Retry / Logout
```

Account creation automatically signs the user in through Firebase. Authenticated
content is keyed to UID so changing accounts discards account-specific view state.
Later services must cancel old user listeners, clear cached presentation data, and
query only the current UID's subtree when accounts change or sign out. Propagate
errors; do not report a sign-out success if the SDK throws. Authentication itself does not create profiles. Task 2 saves a profile only after
validated onboarding submission and uses its existence as the durable completion
state. Reads use the server; offline/cache failures never imply a missing profile.

## Firestore ownership and backend security

`firestore.rules` uses explicit owner-scoped collections rather than a recursive
owner-write wildcard. Profiles and devices have schema, type, range, and timestamp
validation. Reads are owner-only. Profile/device creation timestamps are immutable;
updatedAt must be request.time. Profile deletion is denied until coordinated account
cleanup exists. Device creation requires an existing profile; record source cannot
change on update. Owners may delete their device records.

Measurement reads and validated creation are owner-only. Records are immutable:
updates/deletes are denied. Creation requires a profile, an owned device record
with simulated source, versioned metadata, valid finite numeric metrics and a server
ingestion timestamp. See Task 4 below for the payload and technical limits. Risk-assessment reads are owner-only and all client writes are denied;
only a future trusted analytics backend may originate assessments. Unknown nested
collections and top-level users listing are denied.

Rules are local source until published to Firebase; a local file does not secure
an existing database. `firebase.json` points at this rules file and configures local
emulators. Before live persistence, deploy these rules. Local emulator tests cover
owner/cross-user/anonymous reads and writes, schema validation, immutable fields,
and forbidden assessment generation. Update rules and their tests with each future
schema change; never add overlapping permissive rules. Use one default database
and owner-scoped queries; rules are not query filters.

Admin/server SDKs bypass Firestore rules. Future backends must independently verify
Firebase ID tokens, derive the UID from the verified token, authorize every request,
validate inputs, restrict access to the requesting user's records, and enforce
least-privilege service permissions. Never trust a UID sent in a request body.

The supplied `GoogleService-Info.plist` is normal Firebase client configuration,
not a server credential. Its API key is not an authorization boundary. Private API
keys and service-account credentials remain server-side. Do not add LLM/provider
SDKs or calls during these foundation tasks.

## Task 2 data contracts and persistence

Paths in the single `(default)` Firestore database:

```text
users/{Authentication UID}                  UserProfile
    devices/{deviceId}                     Device
    measurements/{measurementId}           Immutable Measurement
    riskAssessments/{assessmentId}          Future trusted assessments (draft model only; no flow)
```

`UserProfile` stores uid, firstName, integer age, sex, height, weight, heightUnit
(`cm`), weightUnit (`kg`), schemaVersion (1), createdAt, and updatedAt. Sex options
are female, male, intersex, and preferNotToSay. Names are trimmed and reject control
characters; the client limits names to 80 UTF-8 bytes and 80 characters. Age 1–130,
height 30–300 cm, and weight 1–700 kg are broad data-entry sanity limits, never
medical thresholds or risk criteria. Numeric values must be finite. Unknown future
fields require a deliberate schema/rules update; Codable readers tolerate extra
fields. No other personal or medical information is collected.

`UserService` supports fetch/create/update through an injected `UserServicing`
interface. Missing profiles return nil; read/decode errors remain errors. Creation
uses a server transaction that writes only if the UID document is absent. Retrying
an uncertain success does not overwrite an existing profile. Updates preserve UID,
createdAt, and unrelated fields. createdAt/updatedAt are Firestore server timestamps;
models decode committed values as Foundation Date. Writes require connectivity
and return only after server confirmation and readback. No offline queued write is
reported as completed onboarding.

`DeviceService` supports save/upsert, fetch-one, and fetch-list under the current
UID. Device records have deviceId, status (`registered`/`inactive`), source
(`simulated`/`physical`), optional firmwareVersion/lastSeen, schemaVersion, and server
createdAt/updatedAt. Nil optional values are stored as null. Status describes a
stored record, never a live connection. Task 4 creates a clearly simulated development device on the first dashboard test
save if absent. There is no pairing UI, hardware capability claim, or BLE implementation. Observation lastSeen is a
supplied observation timestamp, not fabricated device activity.

`Measurement` has measurementId, deviceId, acquisition timestamp, source
(`simulated`/`device`), optional qualitative signalQuality, metrics, schemaVersion,
and ingestion createdAt. Metrics use `[String: MetricValue]`, where each value has
a Double and explicit unit. Research-defined keys can evolve without adding fixed
systolic/diastolic/heartRate fields. This is a numeric observation contract, not a
raw waveform storage specification. Task 3 generates local synthetic numeric
samples; Task 4 validates and persists them with server ingestion timestamps. Task 5 adds a draft `RiskAssessment` representation without selecting clinical
semantics or enabling persistence; the trusted-backend path remains reserved.

Services do not accept arbitrary UIDs from views. They obtain the current UID from
the injected Authentication provider, capture it before requests, and recheck it
after asynchronous work. UID-keyed account roots prevent old profile presentation
state from leaking to another account. Server rules remain the final authorization
boundary. No sensitive profile values are logged.

## Task 3 source contract and development device

`MeasurementSource` is a MainActor protocol with deviceId, isRunning,
latestMeasurement, async throwing start(), and idempotent stop(). start() returns
an `AsyncThrowingStream<Measurement, Error>` for a single consumer-owned session.
Starting an active session throws. Stop finishes the stream and clears the source's
latest sample. Buffered values may drain when a stream finishes; canceled account
UI must discard them. Consumer cancellation or releasing a stream stops that
session. Old termination callbacks cannot stop a newer session.

`OnDemandMeasurementSource` adds generateMeasurement() as a development capability.
Future BLE sources implement the base protocol and do not need a fake manual
sampling command. Measurement, MetricValue, and their source/quality enums are
Sendable and explicitly nonisolated, allowing future off-main signal parsing.

`SimulatedMeasurementSource` generates exactly one sample per request while active;
start does not generate a sample and there is no timer/background collection. It
uses UUID measurement IDs, the local clock, source simulated, signalQuality unknown,
schemaVersion 1, and named metrics with explicit units. The metric factory is
injectable; defaults are arbitrary independent heartRate/bpm, systolic/mmHg and
diastolic/mmHg examples. Their random windows are synthetic data-generation
parameters, not medical thresholds, distributions, hardware limits, or a model.
Empty metrics, nonfinite values/dates, blank units/keys, and invalid IDs are rejected.
No risk output or medical interpretation is produced.

The current simulator stream uses bufferingNewest(1) for bounded latest-preview
delivery. Slow consumers may miss intermediate events; it is not a lossless history
or raw-signal transport. Task 4 directly captures the exact on-demand return value and serializes its save
with a retryable pending sample, rather than relying on this preview buffer.
The general source protocol does not require this buffering policy. Research-driven
time-series, grouped observations, derived features, waveform payloads/references,
and other signals can be added through versioned models without binding source
consumers to these three example metric keys. Do not invent those payloads now.

`DevelopmentDevice.representation()` provides a local Device with software ID
`development-simulator`, simulated source, registered record status, nil firmware
and nil lastSeen. These are local descriptor creation dates, not server timestamps.
The descriptor is usable even without a cloud/physical device registration. It
never claims discovered hardware, battery status, firmware behavior, or sensors.
A later DeviceService registration still uses the existing server timestamp path.

Generated Measurement.createdAt is local generation time until persisted.
MeasurementService replaces it with a server ingestion timestamp on writes; acquisition timestamp
continues to identify when the source produced the observation.

Authenticated, profile-complete users can open Local Preview Simulator from the
Profile tab, start it, and press Generate Test Measurement. The view model uses
an injected OnDemandMeasurementSource and updates its preview through the base
measurement stream. It handles errors, rejects a physical/mismatched device, and
stops/clears the source when leaving the screen. UID-keyed account roots discard
its state on logout/account changes. Neither the source nor this developer feature
contains Firestore queries or performs cloud writes.

## Exact future BLE insertion point

`WatchThePressure/MeasurementSources/BLE/BLEMeasurementSource.swift`

Only `README.md` exists there now; no Swift stub or working hardware behavior is
present. Once the hardware protocol is finalized, implement MeasurementSource at
that path with truthful device/source metadata and startup/stream error handling.
Emit standardized Measurement values; keep persistence, analytics and guidance in
their own layers.

## Task 4 persistence and presentation

`MeasurementService` supports saveMeasurement, fetchMeasurements,
fetchLatestMeasurement and observeMeasurements. All paths derive from the current
Firebase Auth UID. Fetches use the server and recheck identity after awaiting.
Save uses a transaction to create only if absent, assigns createdAt serverTimestamp,
and reads back the committed record. Retrying an identical ID/payload returns the
original; an ID collision with different content is an error. Acquisition timestamps
are canonicalized to Firestore microseconds for stable retry equality. Measurements
cannot be updated or deleted through the client.

Version 1 stores arbitrary named numeric metrics, plus a sorted `metricKeys` array
that exactly enumerates the map keys for security validation. Every nested metric
is validated server-side. Firestore rules cannot iterate maps; this version permits
1–8 entries to keep explicit per-entry checks within the rules expression budget.
Names use ASCII identifier syntax (letter followed by letters/digits/underscore,
max 64 characters); units are nonblank strings up to 32 characters (client uses
UTF-8 byte limit). Values must be finite, without any clinical value thresholds.
This cap is a storage-version constraint, not a feature selection. More entries,
waveforms or grouped observations need a deliberate versioned model/rules change
and research-defined contract; there is no dependency on the three example keys.
Codable readers tolerate the additional storage index without exposing it in UI.

`MeasurementObservation` owns and removes one SDK listener on cancellation or
release. Metadata-aware updates are full snapshots of the newest 100 records, sorted by
acquisition timestamp and document ID descending, buffered newest-one. The next
snapshot replaces the recent window; records outside it remain accessible through
cursor-based older-history pages. Pending local
writes are withheld from displayed data until committed. Invalid records are skipped
with an explicit count; direct fetches throw on invalid records. Cached data is
labeled as cache and an empty cache never becomes a confirmed empty history.

`AccountHomeView` owns one DashboardViewModel shared by Dashboard and History;
tab switching adds no listeners. UID-keyed account teardown stops observers and
clears account presentation. Retry removes the old listener before starting another.
Consumer tasks use weak ownership and session tokens; stale completions cannot
populate another account. The unchanged Auth/profile gate remains authoritative.

Dashboard's manual control starts the injected simulator if needed, captures ONE
returned Measurement directly, registers the simulated device through DeviceService
if absent, then saves through MeasurementService. Only one save can run at a time.
On failure the same sample/ID remains pending for retry; it is not silently replaced
by another generated sample. Server success does not optimistically insert a record:
Dashboard and History both update through the real-time feed. Source stop and account
exit clear the transient sample. Pending samples are not durable across app exit.
No timers, hardware claims or Firestore access are added to MeasurementSource.

Dashboard shows latest/recent observations, acquisition time, all available metrics,
quality and simulated/source metadata, device record status, and load/cache/error
states. Record status does not claim connectivity. History lists recent records or one explicit older page newest first and opens
generic detail views. Swift Charts select a metric
AND unit, ignore missing/nonfinite values, plot chronologically, and group source
series separately. The chart uses at most the latest 100 records; recent preview uses
five. Task 6 limits the live listener and compatibility fetchMeasurements() to 100
records. Older history pages use 50-record server queries and replace one another,
so retained presentation holds at most 100 recent plus 50 older records. Storage
retention policy remains a future deployment decision.

Risk copy remains “Risk analysis pending research validation.” There are no scores,
categories, confidence values or model results. Task 4 originally used a separate Guidance tab to reserve
navigation and says “Available after validated risk analysis is configured.” It has
no chatbot, recommendations, provider SDK or backend. Task 5 adds independent
interfaces only and does not make current navigation depend on assessments.

Publish the updated local firestore.rules before live test saves; previously deployed
Task 2 rules deny measurement creation. See `TASK4_VALIDATION.md` for executed tests,
reproduction, manual Firebase actions and verification limits.

## Task 5: four independent layers and insertion points

| Layer | Current contract / exact insertion point | Responsibility and current state |
| --- | --- | --- |
| 1. Measurement collection | `MeasurementSources/MeasurementSource.swift`, future `MeasurementSources/BLE/BLEMeasurementSource.swift` | Produce standardized observations; simulator works, no actual BLE. MeasurementService persists synthetic development samples. |
| 2. Future analytics / ML | `Analytics/RiskEvaluating.swift`; future `Analytics/ServerRiskEvaluator.swift`, `Analytics/CoreMLRiskEvaluator.swift` or `Analytics/MLRiskEvaluator.swift` | Evaluate research-defined input windows; only UnconfiguredRiskEvaluator exists and throws notConfigured. No model architecture selected. |
| 3. Structured output | `Models/RiskAssessment.swift`; future backend-owned `users/{uid}/riskAssessments/{assessmentId}` | Preserve input references, model version, validity and optional research-defined outputs. No assessment service, normal-flow creation or persistence. |
| 4. Future guidance | `HealthGuidance/HealthGuidanceProviding.swift`; future `HealthGuidance/HealthGuidanceService.swift` → planned `backend/functions/src/healthGuidance.ts` | Backend explains authorized validated assessments with controlled context; only UnconfiguredHealthGuidanceProvider exists and throws notConfigured. No remote calls. |

Future implementation paths are documented insertion points, not working Swift or
backend stubs. Existing authentication, UserService, MeasurementService, history,
MeasurementSource and dashboard navigation do not depend on these new interfaces.
An eventual composition root may inject implementations into a future feature.
The current risk/guidance UI remains informational and unchanged.

`RiskEvaluating.evaluate(input:)` accepts RiskEvaluationInput containing an ordered
array of Measurements rather than assuming a single observation. It rejects empty
or duplicate-ID windows but imposes no sampling, window size, signal-selection,
time-series, graph, feature or physiological rules. Caller order is preserved;
research must define its meaning. Future versioned input may hold preprocessed
features, grouped observations, raw-signal references or multiple source channels.
Do not invent those representations now. Backend evaluators must fetch authorized
records and verify provenance instead of trusting caller-supplied measurements.

CNN/GNN/transformer/classical/hybrid approaches remain possibilities. Signals,
dimensionality, time/graph structure, reliability, preprocessing, feature engineering,
labels, sample size, datasets, validation and calibration must be established first.
No training, inference, thresholds, diagnoses or hypertension probabilities exist.
CoreML integration, if later justified, must preserve these research gates and have
an independent backend acceptance/provenance policy before any client-derived
assessment can become trusted server context.

RiskAssessment is immutable, Sendable and Codable. It stores assessmentId,
measurementIds (one or more), modelVersion, createdAt, validity, optional reasonCode,
signalQuality, riskScore, riskLevel and confidence. Validity is unavailable,
needsReview or validated. Unavailable/review-needed records cannot carry result
fields, including during decoding. Score/confidence values require finite numbers
and explicit scaleIdentifier; no probability range, risk taxonomy, categories or
threshold mappings are assumed. riskLevel is an optional future research-defined
code. These structural checks do NOT validate a model or make a client's validated
flag trustworthy. This draft is not a finalized Firestore schema. Future persistence
needs schema versioning, authoritative ingestion timestamps, provenance, model
approval and validity/freshness checks determined by research and the backend.

HealthGuidanceContext currently contains only an assessmentId reference. It cannot
automatically serialize raw signals, a UserProfile, a caller UID or client-authored
assessment scores. User text can still contain sensitive information; a future
backend must handle it under a defined privacy policy and bounds. Backend resolves
assessment ownership from authenticated identity, validates its source/model/validity,
and selects permitted structured context. Future trend summaries or user-approved
profile fields require a deliberate contract/consent update, not automatic inclusion.
GuidanceResponse contains responseId, assessmentId, message and createdAt; decoding
a DTO alone is not proof of safe content. No conversation storage or networking is
implemented. See `SECURE_GUIDANCE_BACKEND.md` for the planned server trust boundary.

## Task 5 security review

The prior rules accepted `source=device` after a client created a physical-labeled
device record. Because both labels were client-controlled, they could not prove
physical acquisition. MeasurementService now rejects non-simulated saves and rules
permit only simulated measurements with a matching simulated device. Existing
physical device records remain descriptive metadata, not verified hardware. Owner
reads of existing records remain supported; reopening device ingestion requires a
hardware/backend provenance design, not just relaxing the label check. Backend
analytics must reject development data for clinical output and never infer trust
from record status, device source or a client validity flag.

Client assessment creation/update/deletion remains denied. Emulator tests explicitly
cover forged validated output, cross-user listing and physical-source spoofing.
UID paths, explicit schema rules, listener teardown and stale-completion protections
were inspected and regression tested. Reviewed source has no direct View queries,
unsafe force unwraps, sensitive logging, private provider keys or service-account
credentials. Scans are a source review, not a guarantee about deployed rules, IAM,
external Firebase settings or unobserved files/history. Firebase plist configuration
is client configuration, not a private provider credential. No live deployment was
performed. Publish the updated firestore.rules; see `TASK5_VALIDATION.md`.

## Task 6 freeze status

A password-first signup interaction remains under simulator UI investigation; see
TASK6_VALIDATION.md. Do not treat the functional freeze as fully accepted until that
regression is resolved or independently verified as an automation-only limitation.
Tasks 1–5 contracts remain independent. No new clinical, hardware or
chatbot feature is enabled. Task 7 should change presentation/interaction while
preserving these functional boundaries, UID isolation, limits and lifecycle behavior.

`MeasurementService.fetchMeasurementPage(after:)` returns a MeasurementPage and
opaque-to-views ordering metadata in MeasurementCursor. Cursor stores authenticated
owner UID, exact timestamp seconds/nanoseconds and document ID. Owner checks precede
queries, identity is checked again after await, and cursor IDs/timestamps are validated
before SDK construction. Equal timestamps use descending document ID as a stable
tiebreaker; there are no offset queries or unbounded fetches. Cursor derives from the
last RAW document, so skipping a corrupt decoded record still advances the page.
A malformed cursor timestamp surfaces a data error rather than crashing. Documents
missing the ordered timestamp are excluded by Firestore and require server repair;
no expensive whole-collection scan is performed to discover them.

The single live listener covers 100 recent records. `fetchMeasurements()` retains
its compatibility name but explicitly returns only the newest 100, throwing on
invalid data. History's separate MeasurementHistoryViewModel fetches one older
50-record page on explicit user action, then replaces it on the next action. Back to
latest discards the page and uses the shared live window. An exactly full page may
need one final empty request to establish end of history. Page requests are serialized,
rejected on wrong owner, and reset/account changes discard late results. Failures
retain the previous page and expose retry. Cached recent data never implies confirmed
empty history, and paging requires a server-confirmed window/connectivity. Recent
updates continue while browsing a fixed older page; new arrivals are seen on return
to latest. There is no automatic infinite scrolling or indefinite memory accumulation.
Chart calculation and validation work are bounded to the live window; Firestore
network/storage work uses asynchronous SDK APIs. No signal/ML work runs on the main
actor. SDK cache retention is separate from in-memory presentation.

AccountHomeView explicitly suspends its listener/source on background and resumes
one observation on active. Suspend keeps committed presentation and the exact pending
retry sample, but invalidates async presentation completions. Logout/exit resets
feed, devices, paging, pending data and feedback. A write already sent may commit
while the app suspends; retry uses the same immutable ID so it cannot duplicate the
record. Uncertain samples remain transient, not an offline upload queue. Tests cover
background/resume, listener release and stale page/save completions. Device loading
and failure are no longer rendered as a confirmed no-device state. Generated storage
metadata is validated before creating any device record or retaining a retry payload.
Device lastSeen must fit Firestore timestamp bounds before conversion.

Automated UI tests live in `WatchThePressureUITests/ApplicationAcceptanceTests.swift`.
The shared scheme includes their separate UI-test target. `npm run test:ios` starts
local Auth/Firestore emulators, runs rule tests and opt-in SDK/unit/UI coverage. UI
launch sets WTP_UI_EMULATORS=1; AppDelegate honors it ONLY in Debug simulator builds,
configures a named ui-acceptance SDK app for demo-watchthepressure and loopback
endpoints before service creation. The named app isolates test Keychain/cache state
from the normal default Firebase app; WTP_UI_RESET_SESSION signs out only the initial
test launch, while OS process relaunch preserves its SDK session.
Release and physical-device builds cannot enable this path. No auth bypass, profile
fixture injection, weakened rules or provider key exists. Normal launch uses the
supplied Firebase configuration. UI tests create actual emulator accounts/profiles
and exercise the app screens and OS process relaunch; they do not touch live data.

See `TASK6_VALIDATION.md` for final executed results, acceptance coverage, known
limits and remaining Firebase/physical-device actions. Firestore rules still require
publication to the live project; no deployment or UI redesign is part of Task 6.

## Task 7 native product presentation

Home, History, Device, and Profile are native tabs with their own NavigationStacks.
One account-owned DashboardViewModel still supplies the feed and device records;
tab changes never create duplicate Firestore observers. Guidance is contextual from
Home and Measurement Detail, rather than an unavailable fifth primary tab. Logout
lives in Profile; onboarding and failed profile loading retain their logout action.

`AppDesign.swift` defines a small presentation vocabulary. White/black native
canvases, adaptive brand red and supporting text assets, native text styles, flat
metric sections, and grouped settings/detail lists share one implementation for both
appearances. Color components use explicit fractional strings (`1.000`, not `1`):
asset compilation interprets integer strings as byte components. Native Liquid Glass
is limited to system navigation/tab controls and the compact detail action. The
existing iOS 26.5 minimum permits native glass and minimizing tab APIs; Reduce Motion
disables tab minimization and explicit numeric/chart/feed animations.

Measurement presentation iterates available metric keys and units; familiar example
names affect display order only. Chart selection uses metric plus unit, does not
convert units or invent thresholds, and provides a nearest-point readout and a native
All Values sheet. Home shows a compact subset; detail shows all available metrics.
Device presentation uses stored status and optional metadata, clearly labels simulation,
and makes no live hardware connection claim. Save haptics follow actual manual-save
state, rather than every background feed update. Signal quality is textual, with
simulated unknown quality clearly distinguished from validated usability.

Risk analysis remains explicitly pending research validation. Guidance remains
informational and unconfigured, with no fabricated conversations or advice. The
future Task 5 assessment/guidance contracts remain unchanged. No profile editing,
new schema, query, hardware behavior, risk evaluation, or remote provider was added.

See `TASK7_DESIGN_AND_VALIDATION.md` for screen coverage, screenshots, actual tests,
and limitations. The Task 6 password-first simulator signup failure remains visible
in the unchanged acceptance assertion; Task 7 does not claim the full suite is green.

## References

- [Firebase Apple password authentication](https://firebase.google.com/docs/auth/ios/password-auth)
- [Firebase authentication state observation](https://firebase.google.com/docs/auth/ios/start)
- [Firestore ownership rule conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)

## U.S. profile presentation

Onboarding collects height as whole feet plus additional inches (0 up to, but less
than, 12), and weight in pounds. OnboardingViewModel validates and converts these
through Shared/ProfileUnits.swift before passing centimetres/kilograms to ProfileInput
and UserService. Profile displays existing stored values as feet/inches (nearest
whole inch, carrying 12 inches to the next foot) and pounds (up to one decimal).
Firestore profile schema, canonical cm/kg units, rules and historical records remain
unchanged. Measurement values retain their recorded units; current development
blood-pressure and pulse examples remain mmHg and bpm, also used in U.S. practice.

Validation (2026-10-28): simulator build/test succeeded; the 60-test Swift run
passed with the opt-in Firestore emulator integration test skipped. Conversion,
rounding, invalid U.S. input and zero-inch cases are covered. UI acceptance inputs
now use feet/inches/pounds; UI and live Firebase flows were not rerun for this change.

## Offline XGBoost research preview

The saved XGBoost booster is exported by `research/bp_xgboost/export_ios.py`
into a versioned bundle resource. `BPResearchClassifier` evaluates the trained
numeric trees in Swift, including XGBoost's missing-value branch directions,
per-class initial margins and softmax. No Python or network access is needed on
the phone. The app adapter accepts only simulated readings, checks pressure
inputs and units, maps optional heart rate to pulse, and supplies a disclosed
fictional age of 45. The preview is shown in Measurement Details (Home and
History) and the Local Simulator. Its result is a dataset category, never a
`RiskAssessment`. It is not saved, sent to Guidance, or used for notifications.
The existing clinical placeholder and Firestore paths and rules are unchanged.

See [the training and export instructions](../research/bp_xgboost/README.md).

## Timed recording and nearby clinics

The account shell now presents Home (recording), History (current session and a
link to previously saved records), Clinics, and Profile. The Device and Local
Simulator entry points are retired. The recording reads versioned prerecorded
values from the app bundle, synced from `backend/recording/BPRecordingSamples.json`.
There is no physical device and no hosted recording endpoint. The example source
stays marked simulated internally and clearly distinguished from personal readings
in the UI. Session data is transient and is not written to Firestore.

Start Recording advances the JSON sequence on a foreground task. The existing
XGBoost classifier labels each sample High, Low, or Medium (the model's
`neither` bucket). Both abnormal example categories show an in-app
acknowledgment and pause the session; acknowledging High opens Nearby Clinics.
The example classifier does not produce a clinical assessment, write to history
on the server, or contact anyone.

Nearby Clinics uses MapKit search and map pins. It accepts city/ZIP without
location access and offers a one-shot, while-in-use location request. Directions
open Apple Maps. The emergency help control is independent of the example
classifier and only hands off to the phone after explicit user confirmation.
The app does not alert clinics or dispatch emergency services.

## Recording notification and Forecast / Guidance

Recording precomputes the next High or Low **example** using the on-device
classifier and schedules one ordinary iOS local notification with the default
sound. The app does not run a continuous background task. Foreground UI catches
up to the scheduled timestamp on return and pauses at the notice. Resume arms
the next run, and stop/sign-out cancels the run's pending notification. The
notification explicitly says it was prerecorded. Notification authorization,
Focus, mute and sound settings still apply. No critical-alert entitlement is used.

The Forecast tab shows the latest reading from the current example recording.
It builds daily medians, calendar-day lags and trailing-week summaries from
the samples already played. Missing days follow the tree's native XGBoost
missing branches. Two on-device regressors estimate the daily median exactly
five calendar days after the latest input day, then round both predictions to
the nearest 2 mmHg. A preview with fewer than three observed days is outside
the study's evaluated history requirements. The study holdout errors describe
raw predictions for one participant and remain separate from the recording
forecast. The assessment, alerts and personal records do not use the forecast.

Guidance Chat is linked from Forecast. Its authenticated Firebase callable sends
only the user's opted-in question text to Groq for topic selection and returns
predefined education. No patient record, assistant advice, assessment or profile
is sent to or fetched by this endpoint. See `backend/functions/README.md` for
Secret Manager and deployment; the old assessment-backed design remains future.

Verification: the simulator build and Swift suite completed (67 reported tests,
one opt-in Firebase SDK integration case skipped). The focused emulator UI flow
passed both recording alerts, the clinic handoff, Forecast output rendering,
and the Guidance consent gate; all 15 Firestore rules tests passed. Three Node
tests verified the prompt routing/output allowlist using a mock provider.
Physical notification sound delivery and live Groq calls were not tested.
