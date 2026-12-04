# Task 5: integration seams and security validation

Implemented October 3, 2026. Read ARCHITECTURE.md and inspected Tasks 1–4 before
modification. The existing authentication, onboarding, UID ownership, device service,
simulator, dashboard/history pipeline and navigation remain functional.

## Requested status

1. **ML insertion point:** `WatchThePressure/Analytics/RiskEvaluating.swift` exposes
   a Sendable async protocol over an ordered measurement window. Future
   ServerRiskEvaluator, CoreMLRiskEvaluator or MLRiskEvaluator can implement it.
   No CNN/GNN/transformer/classical/hybrid architecture, features, preprocessing,
   sampling or medical thresholds were selected. UnconfiguredRiskEvaluator only
   throws notConfigured; nothing wires it into normal app flow.
2. **RiskAssessment:** immutable Codable/Sendable draft output stores observation
   IDs, model version, date, validity/quality metadata and optional score/category/
   confidence. Numeric outputs specify their scale; no probability range or risk
   taxonomy exists. Unavailable/review-needed records cannot contain results, even
   during decoding. Structural validation is not clinical validation or proof of
   trusted provenance. No normal-flow assessment creation/persistence was added.
3. **Guidance insertion point:** HealthGuidanceProviding and future
   `WatchThePressure/HealthGuidance/HealthGuidanceService.swift`. Context includes
   only an assessment reference, without automatic raw data/profile/UID inclusion.
   GuidanceResponse describes a future response. UnconfiguredHealthGuidanceProvider
   throws notConfigured and never returns recommendations or makes network calls.
4. **Backend architecture:** planned `backend/functions/src/healthGuidance.ts`,
   authenticated UID/ownership checks, authoritative assessment lookup/validation,
   minimized approved context, server-owned prompts/provider/model/output controls,
   rate limits, privacy-conscious logging, and Secret Manager credentials. No backend
   or Groq implementation exists. See SECURE_GUIDANCE_BACKEND.md for requirements.
5. **Security fixes:** prior rules accepted client-created physical-device labels
   as permission to submit device-source measurements. Rules now allow only
   simulated-source measurement creation tied to a simulated owned device.
   MeasurementService rejects device-source saves before a transaction. Device
   labels remain descriptive/unverified; generic display copy now states this.
   Existing owner reads are preserved; physical ingestion requires a future trusted
   design. Assessment client writes remain denied. Backend must never trust client
   provenance/validity flags or bypass authorization merely because Admin SDK is used.
6. **Intentionally absent:** ML training/inference, probabilities, diagnoses, clinical
   category thresholds, real BLE, fake risk results, assessment persistence, remote
   LLM/Groq calls, provider keys, recommendations, backend deployment and UI redesign.
7. **Verification:** 50 Swift tests and 15 Firebase rule emulator tests passed;
   final unsigned generic iOS device Debug build succeeded. Existing AppIntents
   metadata warning remains; no Swift compiler warnings in final verification.

## Review scope and findings

Inspected services, session/root lifecycle, source/simulator, model metadata,
SwiftUI views, Firestore rules, Firebase configuration, and existing tests. Source
scans included key/private-key/service-account patterns, force unwraps, sensitive
logging, raw SDK/query placement and UID path construction. No private provider
keys/service-account credentials, unsafe force unwraps, sensitive logging or raw
Firestore queries in views were found. UID constants in tests are fixtures;
production services derive the UID from Firebase Auth. The Firebase client plist
was preserved and is not a private server/provider credential.

Auth and measurement listeners already use ownership/cleanup; tests exercise
repeated start, removal on retry/stop/owner release and stale completion protection.
No authentication or source rewrite was necessary. One test warning about a weak
variable was removed using a weak closure while preserving the release assertion.
A source review cannot prove live deployment/IAM settings or absence of secrets
outside reviewed files/history. The project is untracked in an enclosing Git repository; no project commit-history
secret audit was performed.
The current full-history listener and transient pending-save limitations remain
as documented in Task 4; no unrelated retention/queue redesign was performed.

## Tests and evidence

Six new Swift contract tests cover multi-observation input without fixed metric
selection, invalid/duplicate windows, explicit unavailable evaluator/guidance,
minimal context serialization, no result fields for unavailable/review-needed
assessments, finite output values with arbitrary scales, and decode-time invariants.
Test-only assessment fixtures have no clinical meaning and are not normal app data.
Existing SDK integration additionally rejects client device-source saves while
preserving synthetic generation → server write → feed → restored history.

Two new emulator tests cover physical-source spoofing (including a source-matching
client-created physical device) and forged validated assessments, updates and
cross-user/anonymous listing/writes. Existing 13 rule tests still pass. The emulator
fixtures bypass rules only to seed assessment read tests, not to originate actual
clinical outputs. Tests use the local demo project; live Firebase data was untouched.

Evidence:

- `/private/tmp/watchthepressure-task5-integration.log`
- `/private/tmp/watchthepressure-task5-build.log`
- Full xcresult path is recorded in the integration log.

Reproduce `npm run test:ios` under `tests/firestore/` with Java 21, Node and Xcode's
iPhone 17 Pro iOS 26.5 simulator. Existing Task 2 instructions explain opt-in and
build/cache environment variables. Standard Xcode runs skip the integration test
unless the emulator build setting is enabled. Live Firebase/UI taps, an OS process
relaunch and physical-device signing are not claimed as tested.

## Manual actions

Publish the updated firestore.rules to the intended Firebase project before relying
on the new simulated-only write restriction. No rule deployment was performed.
No LLM key, Secret Manager resource, function deployment or provider setup is
required for this task. Before actual ML/guidance implementation, research must
finalize/validate contracts and backend authorization, provenance, safety, privacy,
consent and retention controls must be implemented and tested. The existing risk
and Guidance placeholders remain unchanged. No UI redesign was begun.
