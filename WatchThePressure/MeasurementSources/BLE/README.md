# Future BLE insertion point

The future implementation belongs at:

`WatchThePressure/MeasurementSources/BLE/BLEMeasurementSource.swift`

It will conform to `MeasurementSource` and emit standardized `Measurement` values
through the same stream consumed downstream. It does not need to conform to the
simulator-only `OnDemandMeasurementSource` capability.

This directory contains documentation only. There is no working BLE source, stub,
CoreBluetooth integration, permission request, invented UUID/characteristic,
battery capability, sensor specification or firmware behavior.

Implement only after the hardware team supplies and validates its protocol and
outputs. Handle actual connection errors through startup throws/stream failures,
cleanup on stop/cancellation, bounded delivery, and accurate source/time metadata.
Parsing or signal work can run off the main actor and pass Sendable Measurement
values across the boundary. The eventual source must not own Firestore queries,
medical thresholds, ML evaluation or LLM calls.

Named numeric metrics remain extensible. If research requires raw waveforms or
richer observations, evolve a versioned acquisition payload alongside this
contract deliberately; do not flatten unvalidated waveforms into arbitrary fake
features or encode arrays as metric names. Nothing in the source protocol assumes
heartRate, systolic or diastolic exist.
