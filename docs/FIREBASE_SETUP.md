# Firebase setup and validation

This records Task 1 setup. For current profile schemas, updated rules, onboarding,
and emulator tests, use `TASK2_DATA_ARCHITECTURE.md` and `ARCHITECTURE.md`.

## Supplied configuration

- Firebase project: `watchthepressure-149ae`.
- iOS bundle ID: `com.watchthepressure.app`.
- `WatchThePressure/GoogleService-Info.plist` exists and matches the target.
- The Xcode filesystem-synchronized source group includes the plist as a resource.
- SPM resolves Firebase iOS SDK 12.19.2. The target links FirebaseCore, FirebaseAuth,
  and FirebaseFirestore. No Analytics, BLE, ML, or LLM feature has been added.

The plist is preserved as provided; no credentials have been fabricated. Local
inspection cannot confirm project availability, enabled sign-in providers, remote
Firestore rules, or console permissions.

## Manual console configuration

1. In the supplied project's Firebase console, enable Authentication → Sign-in
   method → Email/Password. Configure the project's desired password policy.
2. Create one Cloud Firestore database named `(default)` if it does not exist.
   Choose a suitable region deliberately. Do not leave permissive test-mode rules.
3. Review and publish the repository's `firestore.rules` in the Firestore Rules tab,
   or use an installed Firebase CLI:
   `firebase deploy --only firestore:rules --project watchthepressure-149ae`.
   This task does not deploy rules or create cloud resources.
4. Select your Apple development team in Xcode to run on a physical device. The
   current deployment target is iOS 26.5; use a compatible device/simulator.

If the bundle ID changes, register that iOS app in Firebase, download its real
`GoogleService-Info.plist`, and replace the bundled file. If the plist is missing,
register/download/include it in the app target. Never substitute placeholder keys.

## Verification commands

From the repository root:

```sh
xcodebuild -project WatchThePressure.xcodeproj -scheme WatchThePressure \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/WatchThePressure-Build CODE_SIGNING_ALLOWED=NO build

xcodebuild -project WatchThePressure.xcodeproj -scheme WatchThePressure \
  -destination 'platform=iOS Simulator,name=<available simulator>' test
```

Use an actually installed simulator name; the placeholder is not executable as-is.
For simulator login checks, build with `CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-`.
Firebase stores its session in Keychain, which requires the signed simulator app's
application identifier entitlement. An unsigned simulator build can fail sign-in
with `ERROR_KEYCHAIN_ERROR` and `SecItemAdd (-34018)`.
Build/test results and limitations for this implementation are in `TASK1_VALIDATION.md`.

## Authentication acceptance checks (require configured Firebase)

- Fresh launch with no session shows login after restoration finishes.
- Create Account with matching password creates one user and opens the placeholder.
- Logout returns automatically to the authentication screen.
- Login with that account opens the placeholder.
- Terminate/relaunch after login restores the SDK session without retyping a password.
- Wrong credentials and offline submissions show an error and allow retry.
- Duplicate submissions are blocked while a request is in progress.
- Changing form mode clears passwords and errors.
- Sign in as a second user: authenticated UI state belongs only to the new UID.
- A build with missing/mismatched plist displays the setup-required screen.

Use dedicated test accounts. No health measurements or profile documents are
written by this task. Password reset, email verification, and full onboarding are
outside Task 1's requested authentication scope.

## Firestore acceptance checks (before later persistence)

With the Firebase Rules Emulator or console Rules Playground, verify that:

- unauthenticated access to `users/alice` and nested documents is denied;
- Alice may access `users/alice` and `users/alice/measurements/example`;
- Alice cannot read/write Bob's profile or nested documents;
- Alice cannot list the top-level users collection or access unrelated paths.

These are required checks for later persistence and are not claimed as executed in
Task 1. Add automated emulator tests with each finalized Firestore schema.
