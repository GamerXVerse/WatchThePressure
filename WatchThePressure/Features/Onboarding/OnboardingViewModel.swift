import Combine
import Foundation

@MainActor
final class OnboardingViewModel: ObservableObject {
    @Published var firstName = ""
    @Published var age = ""
    @Published var sex: ProfileSex?
    @Published var heightFeet = ""
    @Published var heightInches = ""
    @Published var weightPounds = ""
    @Published private(set) var isSaving = false
    @Published private(set) var errorMessage: String?
    private let users: any UserServicing

    init(users: any UserServicing) { self.users = users }

    func submit() async -> UserProfile? {
        guard !isSaving else { return nil }
        errorMessage = nil
        do {
            guard let ageValue = Int(age.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let selectedSex = sex else {
                throw DataServiceError.invalidInput("Enter a whole-number age and select a sex option. You may choose Prefer not to say.")
            }
            guard let feet = Int(heightFeet.trimmingCharacters(in: .whitespacesAndNewlines)),
                  (0...9).contains(feet), let inches = decimal(heightInches),
                  inches.isFinite, (0..<12).contains(inches) else {
                throw DataServiceError.invalidInput("Enter height in whole feet and inches from 0 up to, but less than, 12.")
            }
            let heightValue = ProfileUnits.centimeters(feet: feet, inches: inches)
            guard (30...300).contains(heightValue) else {
                throw DataServiceError.invalidInput("Enter a valid height in feet and inches.")
            }
            guard let pounds = decimal(weightPounds), pounds.isFinite,
                  (1...700).contains(ProfileUnits.kilograms(pounds: pounds)) else {
                throw DataServiceError.invalidInput("Enter a valid weight in pounds.")
            }
            let weightValue = ProfileUnits.kilograms(pounds: pounds)
            let input = try ProfileInput(firstName: firstName, age: ageValue, sex: selectedSex,
                                         height: heightValue, weight: weightValue).validated()
            isSaving = true
            defer { isSaving = false }
            let profile = try await users.createProfile(input)
            guard !Task.isCancelled else { return nil }
            return profile
        } catch {
            errorMessage = DataErrorMessage.message(for: error)
            return nil
        }
    }

    private func decimal(_ text: String) -> Double? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator = Locale.current.decimalSeparator ?? "."
        // Strict parsing: no NumberFormatter partial parses or grouping separators.
        return Double(text.replacingOccurrences(of: separator, with: "."))
    }
}
