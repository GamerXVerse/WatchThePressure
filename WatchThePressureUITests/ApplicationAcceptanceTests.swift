import XCTest

@MainActor
final class ApplicationAcceptanceTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        addUIInterruptionMonitor(withDescription: "System password save") { alert in
            guard alert.staticTexts["Save Password?"].exists, alert.buttons["Not Now"].exists else { return false }
            alert.buttons["Not Now"].tap()
            return true
        }
    }

    func testAccountRecordingClinicRoutingRestartAndSecondAccount() throws {
        guard ProcessInfo.processInfo.environment["WTP_FIREBASE_EMULATORS"] == "1" else {
            throw XCTSkip("Start local Auth/Firestore emulators through npm run test:ios.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["WTP_UI_EMULATORS"] = "1"
        app.launchEnvironment["WTP_UI_RESET_SESSION"] = "1"
        app.launch()
        app.launchEnvironment.removeValue(forKey: "WTP_UI_RESET_SESSION")
        if app.buttons["Logout"].waitForExistence(timeout: 3) { app.buttons["Logout"].tap() }
        let email = "ui-\(UUID().uuidString.prefix(8).lowercased())@example.test"
        let password = "emulator42"
        signup(app, email: email, password: password)
        onboard(app, name: "First")
        XCTAssertTrue(app.staticTexts["Welcome, First"].waitForExistence(timeout: 15))
        capture(app, "Recording home")
        scrollTo(app.buttons["recording.primary"], in: app)
        app.buttons["recording.primary"].tap()
        let clinicsAction = app.buttons["View Nearby Clinics"]
        XCTAssertTrue(clinicsAction.waitForExistence(timeout: 12))
        clinicsAction.tap()
        XCTAssertTrue(app.navigationBars["Nearby Clinics"].waitForExistence(timeout: 5))
        capture(app, "Nearby clinics")
        selectTab("Home", in: app)
        scrollTo(app.buttons["recording.primary"], in: app)
        app.buttons["recording.primary"].tap()
        let low = app.alerts["Example reading"]
        XCTAssertTrue(low.waitForExistence(timeout: 16))
        XCTAssertTrue(low.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "classified as low")).firstMatch.exists)
        low.buttons["OK"].tap()
        selectTab("History", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["recording.category"].firstMatch.waitForExistence(timeout: 5))
        capture(app, "Session history")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Welcome, First"].waitForExistence(timeout: 15))
        selectTab("History", in: app)
        XCTAssertTrue(app.staticTexts["Start a recording to see readings from this session."].waitForExistence(timeout: 10))
        selectTab("Profile", in: app)
        capture(app, "Profile")
        scrollTo(app.buttons["Logout"], in: app)
        app.buttons["Logout"].tap()
        XCTAssertTrue(app.textFields["auth.email"].waitForExistence(timeout: 10))
        // Incorrect password stays signed out and gives a user-facing error.
        enter(app, app.textFields["auth.email"], email)
        enter(app, app.secureTextFields["auth.password"], "Wrong-password-42")
        app.buttons["auth.submit"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["auth.error"].waitForExistence(timeout: 10))
        capture(app, "Login error")
        signup(app, email: "ui-\(UUID().uuidString.prefix(8).lowercased())@example.test", password: password, confirmationFirst: true)
        onboard(app, name: "Second")
        XCTAssertTrue(app.staticTexts["Welcome, Second"].waitForExistence(timeout: 15))
        selectTab("History", in: app)
        XCTAssertTrue(app.staticTexts["Start a recording to see readings from this session."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["recording.category"].firstMatch.exists)
        capture(app, "History empty")
        selectTab("Profile", in: app)
        scrollTo(app.buttons["Logout"], in: app)
        app.buttons["Logout"].tap()
    }
    /// Kept as a visible regression, not an expected failure or skipped acceptance.
    func testPasswordFirstSignup() throws {
        guard ProcessInfo.processInfo.environment["WTP_FIREBASE_EMULATORS"] == "1" else {
            throw XCTSkip("Start local Auth/Firestore emulators through npm run test:ios.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["WTP_UI_EMULATORS"] = "1"
        app.launchEnvironment["WTP_UI_RESET_SESSION"] = "1"
        app.launch()
        signup(app, email: "ui-\(UUID().uuidString.prefix(8).lowercased())@example.test",
               password: "emulator42", confirmationFirst: false)
        XCTAssertTrue(app.textFields["onboarding.name"].waitForExistence(timeout: 15),
                      "Password-first signup must reach onboarding.")
    }
    private func signup(_ app: XCUIApplication, email: String, password: String, confirmationFirst: Bool = true) {
        XCTAssertTrue(app.textFields["auth.email"].waitForExistence(timeout: 10))
        app.segmentedControls.buttons["Create Account"].tap()
        enter(app, app.textFields["auth.email"], email)
        if confirmationFirst {
            enter(app, app.secureTextFields["auth.confirmation"], password)
            enter(app, app.secureTextFields["auth.password"], password)
        } else {
            enter(app, app.secureTextFields["auth.password"], password)
            enter(app, app.secureTextFields["auth.confirmation"], password)
        }
        capture(app, "Signup inputs")
        app.buttons["auth.submit"].tap()
    }
    private func onboard(_ app: XCUIApplication, name: String) {
        let passwordSheet = app.sheets["Save Password?"]
        if passwordSheet.waitForExistence(timeout: 2) {
            passwordSheet.buttons["Not Now"].tap()
        }
        if !app.textFields["onboarding.name"].waitForExistence(timeout: 15) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTFail("Onboarding did not appear after signup")
        }
        enter(app, app.textFields["onboarding.name"], name)
        enter(app, app.textFields["onboarding.age"], "30")
        app.buttons["onboarding.sex"].tap()
        app.buttons["Prefer not to say"].tap()
        enter(app, app.textFields["onboarding.height"], "5")
        enter(app, app.textFields["onboarding.heightInches"], "7")
        enter(app, app.textFields["onboarding.weight"], "154")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        capture(app, "Onboarding")
        scrollTo(app.buttons["onboarding.save"], in: app)
        app.buttons["onboarding.save"].tap()
    }
    private func selectTab(_ title: String, in app: XCUIApplication) {
        if !app.tabBars.buttons[title].isHittable, app.tabBars.buttons.firstMatch.exists {
            app.tabBars.buttons.firstMatch.tap() // Expand the native minimized tab bar.
        }
        XCTAssertTrue(app.tabBars.buttons[title].waitForExistence(timeout: 5))
        app.tabBars.buttons[title].tap()
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 {
            if element.isHittable { return }
            app.swipeUp()
        }
    }
    private func enter(_ app: XCUIApplication, _ field: XCUIElement, _ value: String) {
        field.tap()
        // Accessibility may truncate long email values; never infer clear length from it.
        if field.identifier == "auth.email" {
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 100))
        }
        app.typeText(value)
    }
}
