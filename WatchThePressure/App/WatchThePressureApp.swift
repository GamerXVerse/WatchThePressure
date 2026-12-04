import SwiftUI

@main
struct WatchThePressureApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView(appDelegate: appDelegate)
                .tint(AppTheme.accent)
        }
    }
}
