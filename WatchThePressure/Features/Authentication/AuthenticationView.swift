import SwiftUI

struct AuthenticationView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var model: AuthenticationViewModel
    init(auth: any AuthServicing) { _model = StateObject(wrappedValue: AuthenticationViewModel(auth: auth)) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(alignment: .center, spacing: 16))) {
                        BrandMark()
                        VStack(alignment: .leading, spacing: 6) {
                            Text("A clearer view.").font(.title2.weight(.semibold))
                            Text("Your measurements, in context.").font(.subheadline).foregroundStyle(AppTheme.secondary)
                        }
                    }.padding(.vertical, 8)
                }.listRowBackground(Color.clear)
                Section {
                    Picker("Authentication", selection: $model.mode) {
                        ForEach(AuthenticationViewModel.Mode.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    TextField("Email address", text: $model.email)
                        .textContentType(.username).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("auth.email")
                    SecureField("Password", text: $model.password)
                        .textContentType(model.mode == .login ? .password : .newPassword)
                        .accessibilityIdentifier("auth.password").id(model.mode)
                    if model.mode == .createAccount {
                        SecureField("Confirm password", text: $model.passwordConfirmation)
                            .textContentType(.password).accessibilityIdentifier("auth.confirmation").id("auth.confirmation")
                    }
                } header: { Text(model.mode == .login ? "Welcome back" : "Make it yours") }
                .disabled(model.isSubmitting)
                if let error = model.errorMessage {
                    Section {
                        AppErrorView(title: model.mode == .login ? "Couldn't sign in" : "Couldn't create account", message: error)
                            .accessibilityLabel("Authentication error: \(error)").accessibilityIdentifier("auth.error")
                    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                Section {
                    Button {
                        Task { await model.submit() }
                    } label: {
                        HStack {
                            Text(model.mode.rawValue).fontWeight(.semibold)
                            Spacer()
                            if model.isSubmitting { ProgressView().tint(.white) } else { Image(systemName: "arrow.right") }
                        }.padding(.vertical, 8)
                    }.buttonStyle(.borderedProminent).tint(AppTheme.action).controlSize(.large)
                        .disabled(model.isSubmitting).accessibilityIdentifier("auth.submit")
                }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                Section {
                    Label("Blood pressure and nearby care", systemImage: "info.circle").font(.subheadline.weight(.medium))
                    Text("Explore a recording session and find nearby clinics.")
                        .font(.footnote).foregroundStyle(AppTheme.secondary)
                }.listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden).background(AppTheme.canvas)
            .scrollDismissesKeyboard(.interactively).navigationTitle("WatchThePressure")
        }
        .onChange(of: model.mode) { _, _ in model.resetFormFeedback() }
        .onDisappear { model.resetFormFeedback() }
        .sensoryFeedback(.error, trigger: model.errorMessage) { _, new in new != nil }
    }
}
