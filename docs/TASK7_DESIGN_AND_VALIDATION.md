# Task 7 design and validation

## Implemented product experience

1. **Screens:** welcome/login/create account, onboarding, Home, history, measurement
   detail, Device, Profile, local simulator, startup/profile gates, and unavailable
   risk/guidance states now share a native visual language.
2. **Identity:** native text styles, large monospaced measurements, generous whitespace,
   flat health-data sections, and restrained grouped settings/detail surfaces.
3. **Red/white:** white content canvas, dark primary text, adaptive brand-red navigation,
   actions and simulated chart traces. Operation errors use a semantic warning symbol
   and explanatory text; brand red is never a medical classification.
4. **Dark:** system-following black canvas, elevated system list surfaces, light primary
   text, explicit supporting-text and red asset variants. No duplicate screen code.
   Compiled asset components were inspected: integer-looking `1` must be written
   `1.000` to avoid byte interpretation. Supporting text and brand accents are opaque.
5. **Navigation:** four native tabs—Home, History, Device, Profile—with independent
   NavigationStacks and one existing shared dashboard model. Guidance is contextual
   from Home/detail. Profile owns logout; gated profile/onboarding states retain logout.
6. **Glass:** native floating/minimizing tab bar, navigation controls, and a compact
   latest-detail glass button. Health values remain on readable content surfaces.
   Existing iOS 26.5 deployment target is unchanged and supports these APIs.
7. **Symbols:** semantic SF Symbols for health, time/history, stored device, profile,
   signal, warning, information, details and guidance. Decorative symbols are hidden
   from accessibility where the accompanying text already explains them.
8. **Charts:** native drag selection and nearest-point value/time/source readout;
   metric-plus-unit menu; selected-point rule; two timestamp endpoints with span-based
   formatting; restrained grids; separate simulated/unverified-device series. An
   All Values sheet provides an accessible list. No thresholds or risk bands.
9. **Feedback:** native button/sheet/tab behavior, restrained manual-save success/error
   haptics and chart-selection feedback. Background feed arrivals do not trigger save
   haptics. No endless animation, fake loading delay or fabricated connectivity event.
10. **Values:** native numeric content transitions, monospaced digits, and short
    Reduce Motion-aware change animations. Nonfinite optional values show Unavailable.
11. **Disclosure:** latest/detail sheet, device-detail sheet, signal-quality explanation,
    chart-values sheet and storage-metadata disclosure. Home displays a compact metric
    subset; measurement detail displays every available key/unit.
12. **States:** reusable content-shaped redaction, intentional no-measurement/device/
    history states, explicit unavailable risk/guidance, retryable operation errors,
    and existing cached/pending/invalid-data explanations. No invented spinner delay.
13. **Accessibility:** native Dynamic Type styles, vertical accessibility-size headers/hero and adaptive metric grids; textual
    quality/source/status; explicit metric VoiceOver labels with values/units;
    combined history rows and chart point descriptions; native/list touch targets,
    accessible chart-value alternative; guarded numeric/chart/feed animation and
    tab minimization under Reduce Motion. Largest accessibility type was exercised
    in simulator. Runtime VoiceOver, physical haptics and Reduce Motion still require
    device inspection; code guards are not a claim of those runtime tests.
14. **Risk:** explicit “Risk analysis pending research validation” and research context.
    No score, diagnosis, category, confidence or RiskAssessment is manufactured.
15. **Guidance:** intentional informational destination explaining measured data,
    validated assessment and guidance roles. No chat input, fabricated answers,
    backend call, private provider key or medical recommendation.
16. **Reusable components:** AppTheme, SectionHeading, BrandMark, MetricPresentation,
    MetricValueView, SignalQualityView, AppEmptyState, AppErrorView,
    MeasurementLoadingView, MeasurementSummaryView, MeasurementDetailView,
    MeasurementFeedStatusView and SheetDoneButton. This is a small presentation layer.
17. **Validation:** executed results and limitations are recorded below.

## Preserved boundaries

AuthService, AuthenticationViewModel, onboarding/profile ViewModels, UserService,
DeviceService, MeasurementSource/SimulatedMeasurementSource, MeasurementService,
DashboardViewModel, history pagination, analytics/guidance seams, all models and
Firestore rules retain their existing contracts. Views contain no Firestore queries.
Measurements remain owner-scoped at users/{uid}/measurements/{measurementId}.
No Firebase package upgrade, schema change, live deployment or Task 8 work occurred.

The signup SecureFields retain their original native Form bindings and AutoFill
metadata. An attempted visual keyboard/layout change was removed when testing showed
it regressed the baseline flow. No authentication rewrite is included.

## Executed checks

The baseline Debug build passed before redesign. Both light and dark integration
runs passed 57 Swift/unit/Firebase SDK checks, 15 Firestore ownership/schema checks,
and the confirmation-first account → onboarding → save/live update → chart/details
→ Device → history → background/relaunch → profile/logout → invalid-login feedback
→ isolated second-account flow. The password-first signup assertion failed in both
runs, reproducing the Task 6 failure; neither skip nor expected failure hides it.

A separate correct-login presentation test creates a real local Auth account and
writes its profile through owner-authorized Firestore REST, then exercises actual
UI login → empty Home → generated persisted measurement → details → Profile → logout.
It passed in dark mode at accessibility-extra-extra-extra-large text. This does not
substitute for account-creation validation. At that size, the full signup-driven
acceptance failed its eager first-field assertion. Its screenshot shows onboarding
did load, with the field below the enlarged introductory text; that test does not
scroll to lazily materialize the field. Broad large-text signup acceptance is not
claimed as passing. Standard-size signup and the distinct largest-text login flow are
reported separately.

Tests use demo-watchthepressure Auth/Firestore emulators, not the supplied live
project. The Debug-simulator-only named SDK test app remains opt-in. New screenshot
attachments keep actual simulator renders. WTP_TEST_FILTER optionally selects tests
in run-ios-integration.sh; the default full suite still includes the signup regression.

Final standard-size, color-corrected checks again passed the 57 Swift/SDK tests,
15 rules tests and full account/relaunch/isolation UI flow. The extra login
presentation test hit an offscreen-label assertion and delayed simulator idle
notifications, despite the screenshot confirming the persisted measurement on Home.
A later simulator screenshot identified a native Save Password? alert blocking
interactions. A narrowly scoped test-only interruption monitor chooses Not Now on
that specific system alert; application AutoFill/password-saving remains native.
The scroll order was also corrected to reveal the inserted section before querying the
label, and the async test now throws immediately after a failed presentation check.
The repeated-idle run was stopped after recording that failure; Xcode emitted a
cancellation/finalization error and required process termination. That execution is
not reported as a completed or passing suite. An immediate retry could not start
its emulator hub until the preceding process stopped; it ran no tests.

Final isolated presentation reruns, Debug/Release builds and selected screenshots
are recorded in the completion record below.

## Remaining manual verification

Publish the existing firestore.rules to the intended single default database and
confirm Email/Password authentication/configuration before live use. Repeat acceptance
on a signed physical device and the intended Firebase project, including offline
retry/server denial. Verify VoiceOver reading/focus order, Reduce Motion behavior,
and physical haptics. The known password-first signup failure needs a focused
follow-up; the overall acceptance suite remains red until it is resolved.

## Native API references

- [Apple: TabBarMinimizeBehavior](https://developer.apple.com/documentation/swiftui/tabbarminimizebehavior)
- [Apple: Build a SwiftUI app with the new design](https://developer.apple.com/videos/play/wwdc2025/323/)
- [Apple: Explore pie charts and interactivity in Swift Charts](https://developer.apple.com/videos/play/wwdc2023/10037/)

## Final completion record

- Final isolated, color-corrected dark/largest-text presentation test passed in
  58.064 seconds, with all 15 Firestore rules tests passing. It exercises scroll-aware
  actual login, empty Home, saved/generated measurement, detail sheet, Profile and
  logout against local emulators, on the final accessibility layout.
- Standard-size, color-corrected account flow passed in 138.973 seconds; that run's
  57 Swift/SDK checks and 15 rules checks also passed before the later presentation
  test failure/interruption. Earlier completed light/dark full runs likewise passed
  the account flow but failed the retained password-first signup assertion.
- Screenshots: [simulator gallery](task7/SCREENSHOTS.md). The standard dark Home
  capture was taken directly with simctl while inspecting the failed test's actual
  persisted data; largest-text images are attachments from the passing final test.

- A final light-mode attempt was interrupted at the second account's onboarding
  because the native Save Password? system prompt blocked test taps. It is not
  reported as completed/passing. Tests now register a narrowly scoped interruption
  monitor for that prompt; they do not disable AutoFill or alter authentication.

- Final complete light-mode emulator run: **57 Swift/SDK tests passed, 15 rules
  tests passed, account flow passed (138.192 seconds), correct-login presentation
  passed (22.140 seconds), password-first signup failed (27.370 seconds).** The
  overall xcodebuild test exit is 65, with only that retained Task 6 regression in
  the final failing-tests list. It is not a fully green suite.
- Final generic physical-iOS **Debug and Release builds both succeeded**, signing
  disabled for build verification. Only the routine AppIntents metadata warning
  appeared; no new compile errors remain.
- Final light-mode screenshots were visually inspected for Home, chart and Guidance;
  final largest-text dark screenshots were inspected for Home, welcome and detail.
  Simulator appearance/text size are restored to the original light/large settings.
  No live Firebase changes were performed.
