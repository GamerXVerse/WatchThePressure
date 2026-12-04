# Recording and clinic finder

Actual iPhone 17 Pro simulator screenshots from the local emulator UI test:

- [Recording Home](recording-home.png)
- [High example alert](high-example-alert.png)
- [Low example alert](low-example-alert.png)
- [Nearby Clinics after acknowledging the alert](nearby-clinics.png)

Use Home → Start Recording. The first example appears immediately, and new
samples arrive every five seconds while the recording is active. A High or Low
example pauses the sequence. After acknowledging the alert, use Resume Recording
on Home. The History tab lists the current session newest first and links to any
previously saved observations. Starting a new session clears the old session.

In Nearby Clinics, search for a city or ZIP code, or choose Use my location.
Clinic directions open in Apple Maps. The separate Emergency help control is
user-initiated and the app shows confirmation before opening the phone dialer.

The [offline XGBoost evaluation](../../research/bp_xgboost/artifacts/evaluation.json)
reports 1,035/1,035 out-of-fold dataset labels correct under five-fold,
pressure-pair-grouped cross-validation. This is not independent patient-level
validation or a measure of benefit for clinical alerts.

The simulator build and Swift unit suite passed (65 reported cases, one opt-in
Firebase integration case skipped). The focused UI test verified login, both notices,
and the transition to Clinics after the High notice using local Firebase emulators; the 15
rules tests passed. The broader signup run reached onboarding but iOS's system
Save Password sheet blocked the first field. Live Maps results, location
permissions on a physical phone, and actual phone dialing were not verified in
this run.
