# Task 2 implementation and validation

Implemented October 2, 2026. Task 1 authentication, assets, client configuration,
Firebase SDK 12.19.2, and app entry lifecycle are preserved.

## Models

- `UserProfile`: Codable profile with UID, basic onboarding fields, explicit cm/kg
  units, schema version, and server-created/server-updated dates.
- `ProfileInput`/`ProfileSex`: shared validation and sex options including Prefer
  not to say. Broad sanity bounds are not medical thresholds.
- `Device`/`DeviceInput`/`DeviceStatus`/`DeviceSource`: records with no BLE or hardware
  capability assumptions. Only registered/inactive record status is supported.
- `Measurement`/`MetricValue`/`MeasurementSourceType`/`SignalQuality`: extensible
  named numeric metrics with units, acquisition time, source, and provenance.
- No RiskAssessment model or risk UI was introduced: fields remain undefined until
  research establishes their meaning. The trusted Firestore path is reserved.

## Implemented paths and services

All access uses the single default Firestore database. UserService derives the
UID from Authentication and supports server fetch, idempotent transactional create,
and transactional update at `users/{uid}`. DeviceService supports fetch-one,
fetch-list, and transactional save/upsert at `users/{uid}/devices/{deviceId}`.
Both use server timestamps for record creation/update, preserve creation time,
propagate SDK errors, and verify that identity has not changed after async work.

`users/{uid}/measurements/{measurementId}` and
`users/{uid}/riskAssessments/{assessmentId}` are reserved schema/security paths;
there is no ingestion, simulation, analytics, assessment generation, or guidance
service in Task 2.

## Onboarding and recovery

After account creation or login, a server read gates the account root. A confirmed
missing document opens onboarding. A valid existing profile opens saved-profile
application content. Onboarding collects first name, whole-number age, sex selection,
height in centimetres, and weight in kilograms. Validation is shared with the
service. Server-confirmed profile existence is the persisted completion state;
there is no separate mutable local onboarding flag.

Read failures show retry/logout, never onboarding. Write failures keep entered
values and permit retry. Duplicate requests are blocked. Retried profile creation
never overwrites an existing document. UID-keyed roots and session checks prevent
old account data from being displayed for a new account. Offline profile startup
requires reconnecting; offline cached completion is intentionally not implemented.

## Security Rules

Owner-only reads; validated owner profile/device writes; immutable profile UID,
creation dates, and device source; server-confirmed updatedAt; device creation
requires a profile. Profile deletion is blocked until coordinated account cleanup
exists. Unknown nested paths and top-level users listing are denied. Measurement
writes are blocked pending later ingestion rules. Risk-assessment client writes
are always blocked. No healthcare-provider roles or unrestricted test-mode rules
were introduced. These local rules have not been deployed to live Firebase.

## File inventory

Created under `WatchThePressure/`:

- `Models/UserProfile.swift`, `Models/Device.swift`, `Models/Measurement.swift`
- `Services/UserDataContext.swift`, `Services/UserService.swift`,
  `Services/DeviceService.swift`, `Services/DataServiceError.swift`
- `Features/Onboarding/UserSessionViewModel.swift`,
  `Features/Onboarding/OnboardingViewModel.swift`,
  `Features/Onboarding/OnboardingView.swift`
- `Features/Application/AccountRootView.swift`

Modified: `App/AppDelegate.swift`, `ContentView.swift`, and
`Features/Application/ApplicationPlaceholderView.swift`. No Firebase query logic
was added to SwiftUI views. Existing AuthService, auth views/view models and their
tests remain intact.

Other additions/modifications:

- `WatchThePressureTests/ProfileFlowTests.swift`
- `WatchThePressureTests/FirestoreIntegrationTests.swift`
- `WatchThePressure.xcodeproj/xcshareddata/xcschemes/WatchThePressure.xcscheme`
- `firestore.rules`, `firebase.json`, `.gitignore`
- `tests/firestore/package.json`, `tests/firestore/package-lock.json`,
  `tests/firestore/rules.test.mjs`, `tests/firestore/run-ios-integration.sh`
- `docs/ARCHITECTURE.md`, `docs/FIREBASE_SETUP.md`,
  `docs/TASK2_DATA_ARCHITECTURE.md`, `docs/TASK2_VALIDATION.md`

The filesystem-synchronized app/test source groups include new files automatically.
No production npm/Java dependency or app framework was added.

## Verification and limits

- Xcode 26.6 (17F113), Swift 6.3.3, iOS 26.5 simulator.
- Project syntax validation passed.
- Final unsigned Debug build for generic iOS device: **BUILD SUCCEEDED**.
- All 20 Swift tests passed (8 existing authentication, 11 profile/model unit tests,
  and 1 real Firebase SDK integration test); no emulator-test skip in the opted-in run.
- All 9 Node Authentication/Firestore emulator tests passed.
- The real Swift integration test exercised unauthenticated rejection, account
  creation/UID, missing-profile routing, validated onboarding/server persistence,
  retry without overwrite, profile update with immutable createdAt, device upsert
  and read/list, logout/login with existing-profile routing, offline read failure,
  and SDK app recreation restoring the Keychain identity and server profile.
- No Swift compilation errors; the AppIntents metadata warning is unrelated to
  this app's features.

The initial emulator port 8080 was occupied; the repository uses loopback 8185
and 9195 instead. The simulator integration host initially lacked Keychain access
when unsigned; the runner now uses ad hoc simulator signing. These issues were
resolved and the final integration run passed.

Evidence (temporary artifacts):

- `/private/tmp/watchthepressure-task2-build.log`
- `/private/tmp/watchthepressure-task2-integration.log`
- Unit-only result bundle: `/private/tmp/WatchThePressure-Task2-Tests.xcresult`
- Final full-run result bundle is named in the integration log under
  `/private/tmp/WatchThePressure-Task1-Build/Logs/Test/`.

Commands are documented in `TASK2_DATA_ARCHITECTURE.md`.

The Firebase emulators use `demo-watchthepressure` and localhost only. The Swift
integration test is explicitly gated by the test environment; normal tests skip it
without an emulator. Simulator integration uses ad hoc signing so Firebase can
access Keychain. A temporary Java 21 runtime was downloaded under `/private/tmp`;
no global Java installation was performed.

Live Firebase console configuration, deployed rules, real-device signing, and
literal OS process termination/relaunch acceptance remain manual checks. SDK app
recreation exercises Keychain session restoration and new Firestore/profile
instances, while live restart should still be checked on the configured app.
See `TASK2_DATA_ARCHITECTURE.md` for commands and the acceptance flow.

Manual Firebase actions: enable Email/Password, confirm the default Firestore
database, and publish the updated rules to project `watchthepressure-149ae`.
No live Firebase account or profile was created or altered by the tests.

Task 3 functionality was not begun.
