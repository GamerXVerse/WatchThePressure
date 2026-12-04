import SwiftUI

/// Saved account/profile presentation; no local settings or medical interpretation.
struct ProfileView: View {
    let user: AuthUser
    let profile: UserProfile
    let logout: () -> Void
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    BrandMark()
                    Text(profile.firstName).font(.title.weight(.semibold))
                    Text(user.email ?? "Signed in").font(.subheadline).foregroundStyle(AppTheme.secondary).textSelection(.enabled)
                }.padding(.vertical, 16)
            }.listRowBackground(Color.clear)
            Section("Your profile") {
                LabeledContent("Age", value: "\(profile.age) years")
                LabeledContent("Sex", value: profile.sex.label)
                LabeledContent("Height", value: ProfileUnits.height(profile.height))
                LabeledContent("Weight", value: ProfileUnits.weight(profile.weight))
            }
            Section {
                Label("Follows your system appearance", systemImage: "circle.lefthalf.filled")
                Text("Your profile is stored with your account. These details are not used to calculate health risk.").font(.footnote).foregroundStyle(AppTheme.secondary)
            } header: { Text("About your experience") }
            Section {
                Button("Sign Out", role: .destructive, action: logout).frame(minHeight: 44)
                    .accessibilityIdentifier("Logout")
            }
            Section { Text("WatchThePressure · Not a medical device or diagnostic service.").font(.footnote).foregroundStyle(AppTheme.secondary) }
        }
        .scrollContentBackground(.hidden).background(AppTheme.canvas).navigationTitle("Profile")
    }
}
