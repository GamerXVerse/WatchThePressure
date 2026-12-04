import SwiftUI

/// The app delegate constructs dependencies only after Firebase has been configured.
struct ContentView: View {
    @ObservedObject var appDelegate: AppDelegate

    var body: some View {
        if let error = appDelegate.configurationError {
            ContentUnavailableView(
                "Firebase setup required",
                systemImage: "gearshape",
                description: Text(error)
            )
        } else if let auth = appDelegate.authService, let users = appDelegate.userService,
                  let devices = appDelegate.deviceService, let measurements = appDelegate.measurementService {
            SessionRootView(auth: auth, users: users, devices: devices, measurements: measurements)
        } else {
            VStack(spacing: 20) { BrandMark(); ProgressView("Starting…") }
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(AppTheme.canvas)
        }
    }
}

private struct SessionRootView: View {
    @ObservedObject var auth: AuthService
    let users: any UserServicing
    let devices: any DeviceServicing
    let measurements: any MeasurementServicing

    var body: some View {
        switch auth.session {
        case .restoring:
            VStack(spacing: 20) { BrandMark(); ProgressView("Restoring session…") }
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(AppTheme.canvas)
        case .signedOut:
            AuthenticationView(auth: auth)
        case .signedIn(let user):
            AccountRootView(user: user, auth: auth, users: users, devices: devices, measurements: measurements)
                .id(user.id) // Discard account-scoped view state when identity changes.
        }
    }
}
