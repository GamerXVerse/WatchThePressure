import Combine
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import UIKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var authService: AuthService?
    @Published private(set) var userService: UserService?
    private(set) var measurementService: MeasurementService?
    private(set) var deviceService: DeviceService?
    @Published private(set) var configurationError: String?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Validate before configuring so a missing/mismatched plist produces a useful screen.
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let options = FirebaseOptions(contentsOfFile: path) else {
            configurationError = "Add the Firebase console's GoogleService-Info.plist to the app target, then rebuild."
            return true
        }
        guard options.bundleID == Bundle.main.bundleIdentifier else {
            configurationError = "The Firebase configuration does not match this app's bundle identifier. Download the matching GoogleService-Info.plist from Firebase."
            return true
        }
        #if DEBUG && targetEnvironment(simulator)
        // Explicit opt-in, isolated SDK namespace; Release/device builds use normal Firebase.
        if ProcessInfo.processInfo.environment["WTP_UI_EMULATORS"] == "1" {
            options.projectID = "demo-watchthepressure"
            let name = "ui-acceptance"
            if FirebaseApp.app(name: name) == nil { FirebaseApp.configure(name: name, options: options) }
            guard let app = FirebaseApp.app(name: name) else {
                configurationError = "The local test configuration could not start."
                return true
            }
            let auth = Auth.auth(app: app)
            auth.useEmulator(withHost: "127.0.0.1", port: 9195)
            let database = Firestore.firestore(app: app)
            let settings = database.settings
            settings.host = "127.0.0.1:8185"
            settings.isSSLEnabled = false
            database.settings = settings
            // New emulator runs have empty accounts; only the initial test launch resets.
            if ProcessInfo.processInfo.environment["WTP_UI_RESET_SESSION"] == "1" {
                do { try auth.signOut() } catch {
                    configurationError = "The local test session could not reset."
                    return true
                }
            }
            configureServices(context: UserDataContext(database: database, currentUID: { auth.currentUser?.uid }),
                              auth: auth)
            return true
        }
        #endif
        if FirebaseApp.app() == nil { FirebaseApp.configure(options: options) }
        configureServices(context: UserDataContext(), auth: Auth.auth())
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                           willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // In the foreground the recording screen owns the alert UI.
        notification.request.identifier.hasPrefix(RecordingNotifications.prefix) ? [.sound] : []
    }

    private func configureServices(context: UserDataContext, auth: Auth) {
        userService = UserService(context: context)
        deviceService = DeviceService(context: context)
        measurementService = MeasurementService(context: context)
        authService = AuthService(auth: auth)
    }
}
