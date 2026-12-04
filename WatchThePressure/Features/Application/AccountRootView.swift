import SwiftUI

/// Authentication/profile state is unchanged; ready content owns each tab's navigation.
struct AccountRootView: View {
    let user: AuthUser
    let users: any UserServicing
    let devices: any DeviceServicing
    let measurements: any MeasurementServicing
    @StateObject private var session: UserSessionViewModel
    @StateObject private var account: ApplicationViewModel
    init(user: AuthUser, auth: any AuthServicing, users: any UserServicing, devices: any DeviceServicing, measurements: any MeasurementServicing) {
        self.user = user; self.users = users; self.devices = devices; self.measurements = measurements
        _session = StateObject(wrappedValue: UserSessionViewModel(users: users, expectedUID: user.id))
        _account = StateObject(wrappedValue: ApplicationViewModel(auth: auth))
    }
    var body: some View {
        Group {
            if case .ready(let profile) = session.state {
                AccountHomeView(user: user, profile: profile, measurements: measurements, devices: devices, logout: { account.signOut() })
            } else {
                NavigationStack {
                    Group {
                        switch session.state {
                        case .loading:
                            VStack(spacing: 20) { BrandMark(); ProgressView("Loading your profile…") }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        case .needsOnboarding: OnboardingView(users: users) { session.accept($0) }
                        case .failed(let message):
                            VStack(spacing: 24) {
                                AppEmptyState(title: "Profile unavailable", symbol: "person.crop.circle.badge.exclamationmark", message: "Reconnect to load your saved profile. A failed read never starts onboarding again.")
                                AppErrorView(title: "Let's try again", message: message, retry: { Task { await session.load() } })
                            }.padding(24)
                        case .ready: EmptyView()
                        }
                    }.background(AppTheme.canvas)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Logout", role: .destructive) { account.signOut() } } }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let error = account.errorMessage { AppErrorView(title: "Couldn't sign out", message: error).padding() }
        }
        .task { await session.load() }
    }
}
