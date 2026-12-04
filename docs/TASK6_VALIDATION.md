# Task 6 functional validation

Task 6 adds bounded history paging, lifecycle/error fixes, and stronger local-emulator
acceptance coverage. Functional freeze is not fully accepted while the password-first
simulator signup regression remains unresolved. No visual redesign, BLE, ML,
risk generation or operational AI guidance was added.

## Executed verification

Final local run, 2026-10-03, Xcode 26.6 / iOS 26.5 / iPhone 17 Pro:

| Check | Result |
| --- | --- |
| Swift unit/contract + real Firebase SDK integration | 57 tests in 7 suites passed |
| Auth/Firestore emulator rule tests | 15 passed, 0 failed |
| testAccountToMeasurementRestartAndSecondAccount UI acceptance | Passed, 95.560 seconds |
| testPasswordFirstSignup UI regression | Failed, 27.187 seconds; onboarding not reached |
| Overall npm run test:ios / xcodebuild test | Failed (exit 65), because the retained UI regression fails |
| Generic iOS Debug build, signing disabled | Passed on final code |
| Generic iOS Release build, signing disabled | Passed on final code |

The passing UI flow enters confirmation before password; it is not evidence that
both entry orders work. It verifies the complete screen-driven flow, actual OS
process termination/relaunch with restored authentication/profile/measurements,
incorrect-password feedback and a second account without the first user's history.
The separate failing test prevents that narrower success from masking the ordinary
password-first interaction. The UI failure is visible, not marked expected or skipped.

Local evidence:
- /private/tmp/watchthepressure-task6-final.log
- /private/tmp/WatchThePressure-Task1-Build/Logs/Test/Test-WatchThePressure-2026.10.03_01-18-14--0500.xcresult
- /private/tmp/watchthepressure-task6-debug-build.log
- /private/tmp/watchthepressure-task6-release-build.log

Both generic device builds compile arm64 for iOS with CODE_SIGNING_ALLOWED=NO;
this does not establish signing, installation or physical-device runtime behavior.
Only the nonblocking AppIntents metadata-extraction warning remains in these build
logs; no compilation errors were found.

Live Firebase deployment and signed physical-device acceptance were not run.
Emulators validate client SDK/rules behavior, not live console settings or deployment.
Hardware/ML/provider tests cannot run because those implementations deliberately do
not exist. Real connectivity loss was not simulated through a physical network;
SDK network-disable/cached-read tests and injected write/read errors cover those paths.
A direct manual-style Simulator interaction was attempted after the automated run,
but computer-use observation failed with ScreenCaptureKit SCStreamErrorDomain -3811
(audio/video capture failure). No manual password-entry success is claimed.

Tests use Firebase Auth and Firestore emulators for demo-watchthepressure, never
live accounts. Server rule tests do not use owner/admin bypass for authorization
assertions. One loopback-only Admin fixture inserts malformed imported data to
test defensive decoding; normal saves and isolation checks use authenticated SDKs.

## Changes and fixes

- Live feed and compatibility fetchMeasurements() now return at most 100 records.
  Older history uses exact timestamp/document-ID cursors and 50-record pages.
  Each older page replaces the previous page: presentation retains at most 150
  observations. Equal timestamps cannot cause pagination duplicates or omissions.
- Page requests serialize; failures preserve the displayed page for retry. Reset,
  background and logout invalidate late completions. Returning to latest uses the
  existing live feed rather than starting another listener.
- Background suspends the observer/source. Foreground resumes one observer.
  Committed data and the exact retry sample survive suspension; logout clears
  account presentation and pending samples. In-flight writes may still commit,
  but immutable-ID retry cannot create a duplicate.
- Device loading/error states are distinct from a confirmed absent device.
  Generated storage data is validated before device creation or retaining a retry
  sample. Device dates outside Firestore bounds are rejected before SDK conversion.
- Added separate simulator UI test target, accessibility identifiers, and explicit
  Debug-simulator-only emulator configuration. The test SDK app has its own named
  Auth/cache namespace; normal launch still uses the supplied Firebase project.
  Initial test launch signs out its old emulator session; process relaunch preserves
  it. No authentication bypass or fixture profile is present in the app.
- Password controls retain SwiftUI secure fields and explicit identities. Transient
  form cleanup is attached to the authentication navigation root. No custom text
  adapter, diagnostic counters or password logging is retained. Unsuccessful input
  adapter/local-state experiments were removed; they are not claimed as fixes.
  Email-based account identifiers now use username AutoFill content type, with
  email keyboard; signup uses newPassword, login uses password, and the password
  control is recreated when mode changes. These metadata corrections did not resolve
  the password-first failure. See [Apple AutoFill documentation](https://developer.apple.com/documentation/security/enabling-password-autofill-on-a-text-input-view).

## Acceptance and edge-case coverage

The Swift suite covers auth presentation, invalid/duplicate submissions, invalid
onboarding, missing profiles, read/write failures and retries, account mismatch,
listener release and duplicates, rapid generate requests, immutable duplicate saves,
background/resume, stale completions, flexible/missing metrics, date bounds, and
unconfigured risk/guidance contracts. Fake-service tests verify error presentation;
they are not substituted for server authorization or persistence tests.

The SDK integration test uses real emulator email/password accounts, UID-based
profile creation, onboarding routing, profile update, simulated-device registration
and recreation, simulator generation, committed measurement saves, live observation,
logout/login and SDK/Keychain reconstruction. It tests offline server-read failure
and cached measurement labeling. A 222-observation history verifies the bounded
100-record feed and 50/50/22 older pages, all IDs exactly once. Corrupt imported
numeric data is skipped with an explicit invalid count; direct fetch fails. A second
SDK account is denied access to the first profile and measurement collection.

The UI test drives actual app screens, synthetic generation, dashboard/history,
risk/guidance copy, background/foreground, OS process termination/relaunch,
incorrect-password feedback, logout and a second account with empty history.
The complete flow passed; the separate password-first test failed as recorded above.

## Remaining manual actions and limits

- **Unresolved signup interaction:** XCTest entering password before confirmation
  leaves a password mismatch instead of onboarding on iPhone 17 Pro/iOS 26.5.
  Confirmation-first entry completed the full flow on the final code. A separate
  testPasswordFirstSignup regression is retained as a real failing test, without
  expected-failure suppression. The cause has not been established; it must not be
  assumed to be automation-only. Reproduce manually on simulator/physical device
  and fix or establish that boundary before accepting the functional freeze.
- In Firebase console, confirm Email/Password authentication is enabled and the
  supplied iOS app/bundle configuration is the intended project.
- Create/confirm the single (default) Firestore database and publish the repository's
  firestore.rules before live use. No live rules deployment or account mutation
  was performed by these tests.
- Repeat acceptance with two live test accounts on a signed physical device,
  including relaunch, connectivity loss and server-side denials. Simulator/emulator
  results do not establish live deployment, IAM, App Check or physical-device behavior.
- The initial profile gate intentionally requires a server read; offline launch
  shows a retryable error, not onboarding based on an empty cache. Pending generated
  samples are transient and do not survive process termination.
- History supports forward older pages and return to latest, not arbitrary backward
  page navigation. A full final page can require one empty request to detect its end.
  Live arrivals do not rewrite a displayed older page. Charts use the latest 100.
- Malformed imported documents with no timestamp are excluded by Firestore ordering;
  malformed boundary timestamp types produce a data error. Repair imported data
  through trusted tooling. SDK disk-cache retention is separate from UI memory bounds.
- Version 1 supports 1–8 named finite numeric metrics. Raw waveforms/grouped inputs
  require a deliberate research-defined, versioned storage/rules extension.

## Stable insertion points

Current pipeline: SimulatedMeasurementSource → Measurement → MeasurementService →
users/{uid}/measurements/{measurementId} → shared DashboardViewModel feed →
Dashboard/History. Older pages use MeasurementHistoryViewModel with the same service.

BLE: implement WatchThePressure/MeasurementSources/BLE/BLEMeasurementSource.swift
against MeasurementSource after hardware protocol validation; only README.md exists.
ML: WatchThePressure/Analytics/RiskEvaluating.swift is the existing multi-observation
boundary. A future ServerRiskEvaluator/CoreMLRiskEvaluator/MLRiskEvaluator implements
it and produces a validated RiskAssessment; no implementation is selected.
AI: WatchThePressure/HealthGuidance/HealthGuidanceProviding.swift is the existing
boundary. Future HealthGuidanceService.swift calls a secure backend at the planned
backend/functions/src/healthGuidance.ts; these implementation files do not exist.

Ownership rules are unchanged: own data allowed, foreign/anonymous data denied,
validated immutable simulated measurement creation only, all client assessment
writes denied. No private LLM credentials, direct Groq calls, inference, medical
thresholds or real risk output were found in the reviewed application.

## Reproduction

From tests/firestore, npm ci then npm run test:ios starts both local emulators,
runs rule tests, and invokes xcodebuild test with WTP_FIREBASE_EMULATORS=1. Java 21,
Node and an installed iPhone 17 Pro simulator are required. Optional overrides:
WTP_SIMULATOR_NAME, WTP_DERIVED_DATA_PATH and WTP_SOURCE_PACKAGES_PATH. The latter
uses existing resolved packages without upgrading them. Ordinary Xcode test runs
skip emulator-dependent tests when the explicit build setting is not enabled.
