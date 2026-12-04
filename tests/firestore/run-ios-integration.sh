#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
build_args=(
  -project WatchThePressure.xcodeproj
  -scheme WatchThePressure
  -configuration Debug
  -destination "platform=iOS Simulator,name=${WTP_SIMULATOR_NAME:-iPhone 17 Pro}"
  -derivedDataPath "${WTP_DERIVED_DATA_PATH:-/tmp/WatchThePressure-Build}"
  -parallel-testing-enabled NO
  CODE_SIGNING_ALLOWED=YES
  CODE_SIGN_IDENTITY=-
  WTP_FIREBASE_EMULATORS=1
)
if [[ -n "${WTP_SOURCE_PACKAGES_PATH:-}" ]]; then
  build_args+=(-clonedSourcePackagesDirPath "$WTP_SOURCE_PACKAGES_PATH" -disableAutomaticPackageResolution)
fi
if [[ -n "${WTP_TEST_FILTER:-}" ]]; then
  build_args+=("-only-testing:${WTP_TEST_FILTER}")
fi
xcodebuild "${build_args[@]}" test
