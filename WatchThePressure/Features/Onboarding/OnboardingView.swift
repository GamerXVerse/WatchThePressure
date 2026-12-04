import SwiftUI

struct OnboardingView: View {
    @StateObject private var model: OnboardingViewModel
    @FocusState private var field: Field?
    private enum Field: Hashable { case name, age, heightFeet, heightInches, weight }
    let onComplete: (UserProfile) -> Void
    init(users: any UserServicing, onComplete: @escaping (UserProfile) -> Void) {
        _model = StateObject(wrappedValue: OnboardingViewModel(users: users)); self.onComplete = onComplete
    }
    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("A few details about you").font(.title2.weight(.semibold))
                    Text("Your profile stays with your account. We only ask for these basic details, and don't use them to calculate health risk.")
                        .font(.subheadline).foregroundStyle(AppTheme.secondary)
                }.padding(.vertical, 12)
            }.listRowBackground(Color.clear)
            Section("About you") {
                LabeledContent("First name") {
                    TextField("First name", text: $model.firstName).multilineTextAlignment(.trailing)
                        .textContentType(.givenName).autocorrectionDisabled().focused($field, equals: .name)
                        .accessibilityIdentifier("onboarding.name")
                }
                LabeledContent("Age") {
                    TextField("Years", text: $model.age).multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad).focused($field, equals: .age).accessibilityIdentifier("onboarding.age")
                }
                Picker("Sex", selection: $model.sex) {
                    Text("Select an option").tag(nil as ProfileSex?)
                    ForEach(ProfileSex.allCases) { Text($0.label).tag(Optional($0)) }
                }.accessibilityIdentifier("onboarding.sex")
            }
            .disabled(model.isSaving)
            Section {
                LabeledContent("Height · ft") {
                    TextField("Feet", text: $model.heightFeet).multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad).focused($field, equals: .heightFeet)
                        .accessibilityLabel("Height in feet").accessibilityIdentifier("onboarding.height")
                }
                LabeledContent("Height · in") {
                    TextField("Inches", text: $model.heightInches).multilineTextAlignment(.trailing)
                        .keyboardType(.decimalPad).focused($field, equals: .heightInches)
                        .accessibilityLabel("Additional height in inches").accessibilityIdentifier("onboarding.heightInches")
                }
                LabeledContent("Weight · lb") {
                    TextField("Pounds", text: $model.weightPounds).multilineTextAlignment(.trailing)
                        .keyboardType(.decimalPad).focused($field, equals: .weight)
                        .accessibilityLabel("Weight in pounds").accessibilityIdentifier("onboarding.weight")
                }
            } header: { Text("Measurements") } footer: { Text("You can choose “Prefer not to say” for sex. No additional medical information is collected.") }
            .disabled(model.isSaving)
            if let error = model.errorMessage {
                Section { AppErrorView(title: "Check your profile", message: error).accessibilityLabel("Profile error: \(error)") }
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            Section {
                Button {
                    field = nil
                    Task { if let profile = await model.submit() { onComplete(profile) } }
                } label: {
                    HStack { Text("Save profile").fontWeight(.semibold); Spacer(); if model.isSaving { ProgressView().tint(.white) } else { Image(systemName: "arrow.right") } }
                    .padding(.vertical, 8)
                }.buttonStyle(.borderedProminent).tint(AppTheme.action).controlSize(.large)
                    .disabled(model.isSaving).accessibilityIdentifier("onboarding.save")
                if model.isSaving { Text("Saving your profile securely…").font(.footnote).foregroundStyle(AppTheme.secondary) }
            }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
        .scrollContentBackground(.hidden).background(AppTheme.canvas)
        .navigationTitle("Your profile").scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { field = nil } } }
        .sensoryFeedback(.error, trigger: model.errorMessage) { _, new in new != nil }
    }
}
