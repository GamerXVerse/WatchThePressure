# Task 3 implementation and validation

Implemented October 2, 2026. Authentication, profile-gated onboarding, Firebase
configuration, UserService, DeviceService, Firestore paths and rules remain intact.

## Architecture and implementation

`MeasurementSource` is a MainActor source contract with start/stop, current state,
latest observation, and an AsyncThrowingStream of standardized Sendable Measurement
values. One consumer owns a session. An active source rejects a second start;
stop is idempotent and completes the stream. Cancellation/releasing the stream
stops it. Session tokens protect a restart from older termination callbacks.

Manual generation belongs to the separate OnDemandMeasurementSource capability.
A future BLE source needs only the base contract. SimulatedMeasurementSource emits
one sample per request and no sample merely on start. No timers, SDK queries,
hardware behavior, medical interpretation or risk output exist inside the source.
UUID IDs, device ID, generation timestamp, simulated source, unknown signal
quality, schema version and named metrics are included. Invalid/nonfinite samples
are rejected without replacing the latest valid observation.

Defaults include independent synthetic heartRate/bpm, systolic/mmHg and
diastolic/mmHg examples. Random ranges are arbitrary development parameters and
have no clinical meaning. An injected metric factory can provide other names/units
without changing the Measurement schema, stream or generic metric UI. There is no
assumption that these default keys exist in future observations. Raw waveforms,
time-series grouping and derived features can receive research-driven versioned
payloads later; none is invented or implemented here.

The simulator uses a bounded newest-one stream for a latest-sample preview. It is
not a lossless history channel. Task 4 must choose reliable persistence delivery
and assign Firestore server ingestion timestamps; transient createdAt in Task 3 is
local generation time. No MeasurementService, cloud measurement write, measurement
history or dashboard has been implemented.

## Development device and user flow

DevelopmentDevice.representation() returns a local simulated Device named by the
software-only key `development-simulator`. Firmware/lastSeen are nil; no hardware
identifier, capabilities, BLE UUIDs, characteristics or firmware behavior exist.
Descriptor timestamps are local and it does not create a Firestore device record.
It is available regardless of whether physical/cloud devices are registered.

After login and onboarding/profile loading:

1. Open **Development Simulator** from the saved-profile screen.
2. Press **Start Simulator**.
3. Press **Generate Test Measurement** to produce one sample.
4. Read the explicitly synthetic local sample and its values/units/metadata.
5. Generate again or press **Stop Simulator**. Stop clears the preview.
6. Leaving the screen also stops the source. Account changes discard its state.

The source-injected view model owns controls and errors and receives samples through
the stream. Buttons reflect starting/running/stopped state. It rejects a physical
or mismatched device so the developer UI cannot relabel real device data as fake.
This is a basic development mechanism; dashboard polish remains deferred.

## Exact future BLE location

`WatchThePressure/MeasurementSources/BLE/BLEMeasurementSource.swift`

The directory contains `README.md` only. No Swift BLE stub or actual CoreBluetooth
implementation was added. Implement the base MeasurementSource contract there only
after the engineering team supplies its protocol and validated sensor outputs.

## Files

Created:

- `WatchThePressure/MeasurementSources/MeasurementSource.swift`
- `WatchThePressure/MeasurementSources/SimulatedMeasurementSource.swift`
- `WatchThePressure/MeasurementSources/BLE/README.md`
- `WatchThePressure/Models/DevelopmentDevice.swift`
- `WatchThePressure/Features/Development/DevelopmentMeasurementViewModel.swift`
- `WatchThePressure/Features/Development/DevelopmentMeasurementView.swift`
- `WatchThePressureTests/MeasurementSourceTests.swift`
- `docs/TASK3_VALIDATION.md`

Modified:

- `WatchThePressure/Models/Measurement.swift`: Sendable/nonisolated contracts and
  explicit transient-versus-persisted creation timestamp semantics.
- `WatchThePressure/Features/Application/ApplicationPlaceholderView.swift`: link
  to the development tool and accurate prototype wording.
- `docs/ARCHITECTURE.md`: current source contract, lifecycle, local device,
  synthetic metrics, delivery semantics, BLE insertion point and Task 4 handoff.

Xcode's synchronized source/test groups include new Swift files automatically.
No new package dependency, Firestore rule change or Firebase configuration change
was needed.

## Executed tests

- **33 Swift tests passed**, with the emulator integration test opted in and executed.
  Includes 13 new source/development tests, 19 prior unit tests, and the real SDK
  authentication/profile/device integration test.
- **9 Firebase emulator tests passed**, preserving ownership/schema protections.
- Source tests cover local simulated metadata, start/stop, stopped generation,
  duplicate start, restart, cancellation, stale termination protection, 500 unique
  repeated samples, bounded buffering, Codable round-trip, custom metrics,
  invalid samples, UI-view-model stream consumption, immediate stop-before-start,
  physical-device rejection, and absence of risk fields in the encoded payload.
- Firebase regression checks preserved profile creation/update, idempotent retry,
  device persistence, offline-read errors, Keychain identity restoration and
  existing-profile routing.

The first test pass identified a direct-test stream lifetime issue: discarding the
consumer-owned stream stops its source. Tests now retain it while requesting
samples. Actor-isolation warnings were fixed with nonisolated pure metadata and
metric factories; the production contract remains MainActor. No Swift compiler
warnings remained in the final simulator run. The existing AppIntents metadata
warning is unrelated to this feature.

Final unsigned Debug build for generic iOS device: **BUILD SUCCEEDED**.
No Swift compiler warnings remained; only the existing AppIntents metadata warning
was emitted.

Temporary evidence:

- `/private/tmp/watchthepressure-task3-build.log`
- `/private/tmp/watchthepressure-task3-integration.log`
- Full-run xcresult path is recorded in the integration log under
  `/private/tmp/WatchThePressure-Task1-Build/Logs/Test/`.

Reproduce full regression with `npm run test:ios` under `tests/firestore/`, as
explained in `TASK2_DATA_ARCHITECTURE.md`. Java 21, Node and the installed iOS 26.5
simulator are required. Standard Xcode tests skip the emulator-only integration
unless explicitly opted in. The emulator tests use the local demo project and do
not modify live Firebase data.

## Limits and configuration

No new manual Firebase setup is introduced by Task 3. Live authentication/profile
access still needs Task 2's provider/database/rule configuration. The development
screen is reached after that existing profile gate. Its sample generation needs no
hardware registration or measurement collection access.

The new SwiftUI screen compiled and its view model/lifecycle were tested; the
screen's complete tap flow was not automated as a UI test. Live Firebase and
physical-device acceptance remain separate from local emulator verification.

No BLE, ML, hypertension risk calculation, LLM integration or Task 4 persistence
and dashboard functionality was begun.
