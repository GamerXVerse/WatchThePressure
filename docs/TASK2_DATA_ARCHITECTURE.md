# Task 2 setup and test guide

Read `ARCHITECTURE.md` for the persistent contracts and `TASK2_VALIDATION.md` for
results, file inventory, and verification limits.

## Live Firebase configuration

The Task 1 Firebase plist and SPM dependencies are preserved. Manual actions:

1. Enable Email/Password Authentication in project `watchthepressure-149ae`.
2. Confirm one Firestore `(default)` database exists. Choose its region deliberately.
3. Publish the updated root `firestore.rules` using the console or, from the root,
   an authenticated Firebase CLI:
   `firebase deploy --only firestore:rules --project watchthepressure-149ae`.
   This task tests rules locally and does not change the live project.
4. Select an Apple development team for physical-device signing if needed.

Do not carry forward the broad Task 1 recursive-write rule or permissive test-mode
rules. The new schema requires explicit units/version/UID/timestamps and does not
allow client-written measurement or assessment documents. There were no Task 1
profile writes to migrate. If the live database already has out-of-band profiles
with another schema, migrate them deliberately rather than overwriting them.

## Live acceptance flow

Create a dedicated test account → Authentication creates UID → server confirms
profile missing → onboarding → enter name, whole-number age, sex option, height in
cm, weight in kg → Save profile → server commits `users/{uid}` → saved profile
appears. Terminate and relaunch: Auth restores identity and server profile load
skips onboarding. Logout, then log in as another account: profile state is isolated.

If reads fail, the root shows Profile unavailable with Retry and Logout. It must
never interpret permission, network, or decoding errors as a missing profile. If a
write fails, onboarding retains entered values and offers retry; duplicate submits
are disabled. If creation succeeded but readback failed, retry fetches the existing
profile instead of resetting createdAt or overwriting it. Offline launch currently
requires reconnecting to confirm the profile; this task deliberately does not add
an offline onboarding-completion cache.

No device is created automatically. DeviceService is ready for later features to
save/retrieve records; there is no BLE communication or device management UI yet.

## Local tests

Requirements: Node.js compatible with the pinned Firebase CLI (use Node 22+), Java
21+, Xcode 26.6 and an installed iOS 26.5 simulator for iOS tests. The locked npm
packages are development-only, under `tests/firestore/`; no JS or Java runtime is
bundled in the iOS app.

```sh
cd tests/firestore
npm ci
npm test
```

This starts only Authentication/Firestore emulators on loopback ports 9195/8185
and uses `demo-watchthepressure`. It checks owner access, cross-user/anonymous
access denial, invalid profiles/devices, immutable fields, denied extra paths,
trusted-assessment boundaries, and emulated account/profile/relogin persistence.
The demo project never uses the live database.

To run the actual Swift services against those same emulators:

```sh
cd tests/firestore
npm run test:ios
```

`run-ios-integration.sh` runs an ad hoc signed simulator build with `WTP_FIREBASE_EMULATORS=1`
so Firebase Authentication can access simulator Keychain. The shared scheme
forwards this setting into tests. The named test Firebase app reuses the supplied
client options but routes explicitly to the local demo emulators and uses memory
cache. The normal production app remains configured as in Task 1. Standard Xcode
test runs skip the emulator-only test when not opted in.

Optional environment overrides for the runner: `WTP_SIMULATOR_NAME` (default iPhone
17 Pro), `WTP_DERIVED_DATA_PATH`, and `WTP_SOURCE_PACKAGES_PATH` (reuse already resolved
SPM checkouts). Java must be on PATH. This implementation used a temporary Java
runtime under `/private/tmp`; no system Java installation was performed.

The iOS integration flow checks the real AuthService/UserService/DeviceService,
profile-gated view model, server timestamps, idempotent profile creation, profile
updates, device upserts/readback, fresh profile routing after login, Keychain identity restoration after recreating
the SDK app, and offline server-read failure. Unit tests cover invalid fields, retry paths, duplicate
submits, identity mismatch, and flexible measurement Codable round-trip.

## References

- [Swift Codable mapping](https://firebase.google.com/docs/firestore/solutions/swift-codable-data-mapping)
- [Firestore transactions](https://firebase.google.com/docs/firestore/manage-data/transactions)
- [Security Rules emulator testing](https://firebase.google.com/docs/firestore/security/test-rules-emulator)
