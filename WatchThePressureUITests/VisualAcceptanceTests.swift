import XCTest

/// Uses actual Auth/Firestore emulator accounts and owner-authorized server writes.
/// No application fixture injection, Admin bypass, or live Firebase access.
@MainActor
final class VisualAcceptanceTests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        addUIInterruptionMonitor(withDescription: "System password save") { alert in
            guard alert.staticTexts["Save Password?"].exists, alert.buttons["Not Now"].exists else { return false }
            alert.buttons["Not Now"].tap()
            return true
        }
    }

    func testLoginAndVisualPresentation() async throws {
        guard ProcessInfo.processInfo.environment["WTP_FIREBASE_EMULATORS"] == "1" else {
            throw XCTSkip("Run with local demo emulators.")
        }
        continueAfterFailure = false
        let email = "visual-\(UUID().uuidString.prefix(8))@example.test"
        let password = "emulator42"
        try await createEmulatorAccount(email: email, password: password)
        let app = XCUIApplication()
        app.launchEnvironment["WTP_UI_EMULATORS"] = "1"
        app.launchEnvironment["WTP_UI_RESET_SESSION"] = "1"
        app.launch()
        try require(app.navigationBars.firstMatch.waitForExistence(timeout: 10))
        capture(app, "Welcome and login")
        scrollTo(app.textFields["auth.email"], in: app)
        try require(app.textFields["auth.email"].waitForExistence(timeout: 10))
        app.textFields["auth.email"].tap(); app.typeText(email)
        scrollTo(app.secureTextFields["auth.password"], in: app)
        app.secureTextFields["auth.password"].tap(); app.typeText(password)
        scrollTo(app.buttons["auth.submit"], in: app)
        app.buttons["auth.submit"].tap()
        try require(app.staticTexts["Welcome, Visual"].waitForExistence(timeout: 15))
        capture(app, "Accessible Home empty")
        scrollTo(app.buttons["recording.primary"], in: app)
        app.buttons["recording.primary"].tap()
        let clinicAction = app.buttons["View Nearby Clinics"]
        try require(clinicAction.waitForExistence(timeout: 12))
        capture(app, "High example alert")
        clinicAction.tap()
        try require(app.navigationBars["Nearby Clinics"].waitForExistence(timeout: 5))
        capture(app, "Nearby clinics")
        app.tabBars.buttons["Home"].tap()
        scrollTo(app.buttons["recording.primary"], in: app)
        app.buttons["recording.primary"].tap()
        let low = app.alerts["Example reading"]
        try require(low.waitForExistence(timeout: 16))
        try require(low.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "classified as low")).firstMatch.exists)
        capture(app, "Low example alert")
        low.buttons["OK"].tap()
        app.tabBars.buttons["Forecast"].tap()
        let latest = app.descendants(matching: .any)["forecast.latest"].firstMatch
        scrollTo(latest, in: app)
        try require(latest.waitForExistence(timeout: 5))
        try requireReading("86 / 56 mmHg", in: latest)
        let runForecast = app.buttons["Run Forecast"]
        scrollTo(runForecast, in: app)
        try require(runForecast.isHittable)
        runForecast.tap()
        let result = app.descendants(matching: .any)["forecast.predicted"].firstMatch
        scrollTo(result, in: app)
        try require(result.waitForExistence(timeout: 5))
        try requireReading("134 / 82 mmHg", in: result)
        capture(app, "Recording forecast")
        let guidance = app.buttons["Guidance Chat"]
        scrollTo(guidance, in: app)
        guidance.tap()
        try require(app.navigationBars["Guidance Chat"].waitForExistence(timeout: 5))
        let send = app.buttons["Send"]
        scrollTo(send, in: app)
        try require(send.exists && !send.isEnabled)
        app.navigationBars.buttons.firstMatch.tap()
        if !app.tabBars.buttons["Profile"].isHittable { app.tabBars.buttons.firstMatch.tap() }
        app.tabBars.buttons["Profile"].tap()
        capture(app, "Accessible profile")
        scrollTo(app.buttons["Logout"], in: app)
        app.buttons["Logout"].tap()
        scrollTo(app.textFields["auth.email"], in: app)
        try require(app.textFields["auth.email"].waitForExistence(timeout: 10))
    }
    private enum PresentationFailure: Error { case missingExpectedState }
    private func require(_ condition: Bool, file: StaticString = #filePath, line: UInt = #line) throws {
        guard condition else {
            XCTFail("Expected presentation state was not available", file: file, line: line)
            throw PresentationFailure.missingExpectedState
        }
    }
    private func requireReading(_ expected: String, in row: XCUIElement, file: StaticString = #filePath, line: UInt = #line) throws {
        let text = [row.label, row.value as? String ?? ""].joined(separator: " ")
        guard text.contains(expected) || row.staticTexts[expected].exists else {
            XCTFail("Expected \(expected) in reading row, found \(text)", file: file, line: line)
            throw PresentationFailure.missingExpectedState
        }
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, directionUp: Bool = true) {
        for _ in 0..<12 {
            if element.isHittable { return }
            if directionUp { app.swipeUp() } else { app.swipeDown() }
        }
    }
    private func createEmulatorAccount(email: String, password: String) async throws {
        let signupURL = try XCTUnwrap(URL(string: "http://127.0.0.1:9195/identitytoolkit.googleapis.com/v1/accounts:signUp?key=local-demo-key"))
        let authResult = try await post(signupURL, body: ["email": email, "password": password, "returnSecureToken": true])
        let uid = try XCTUnwrap(authResult["localId"] as? String)
        let token = try XCTUnwrap(authResult["idToken"] as? String)
        let commitURL = try XCTUnwrap(URL(string: "http://127.0.0.1:8185/v1/projects/demo-watchthepressure/databases/(default)/documents:commit"))
        let fields: [String: Any] = [
            "uid": ["stringValue": uid], "firstName": ["stringValue": "Visual"],
            "age": ["integerValue": "30"], "sex": ["stringValue": "preferNotToSay"],
            "height": ["doubleValue": 170], "weight": ["doubleValue": 70],
            "heightUnit": ["stringValue": "cm"], "weightUnit": ["stringValue": "kg"],
            "schemaVersion": ["integerValue": "1"]
        ]
        _ = try await post(commitURL, body: ["writes": [[
            "update": ["name": "projects/demo-watchthepressure/databases/(default)/documents/users/\(uid)", "fields": fields],
            "updateTransforms": [["fieldPath": "createdAt", "setToServerValue": "REQUEST_TIME"],
                                 ["fieldPath": "updatedAt", "setToServerValue": "REQUEST_TIME"]]
        ]]], token: token)
    }
    private func post(_ url: URL, body: [String: Any], token: String? = nil) async throws -> [String: Any] {
        var request = URLRequest(url: url); request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, "Local demo fixture request failed")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
