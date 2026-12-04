import Foundation

/// Self-reported profile information, not a clinical evaluation.
struct UserProfile: Codable, Equatable, Identifiable {
    var id: String { uid }
    let uid: String
    var firstName: String
    var age: Int
    var sex: ProfileSex
    var height: Double // centimetres
    var weight: Double // kilograms
    let heightUnit: String
    let weightUnit: String
    let schemaVersion: Int
    let createdAt: Date
    let updatedAt: Date
}

enum ProfileSex: String, Codable, CaseIterable, Identifiable {
    case female, male, intersex, preferNotToSay
    var id: Self { self }
    var label: String {
        switch self {
        case .female: "Female"
        case .male: "Male"
        case .intersex: "Intersex"
        case .preferNotToSay: "Prefer not to say"
        }
    }
}

/// Validated independently of Firebase so forms and services share the same contract.
struct ProfileInput: Equatable {
    let firstName: String
    let age: Int
    let sex: ProfileSex
    let height: Double
    let weight: Double

    func validated() throws -> Self {
        let name = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 80, name.utf8.count <= 80,
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw DataServiceError.invalidInput("Enter a first name of 1–80 characters without control characters.")
        }
        // Broad data-entry sanity limits, not medical thresholds or risk criteria.
        guard (1...130).contains(age) else {
            throw DataServiceError.invalidInput("Enter a whole-number age between 1 and 130.")
        }
        guard height.isFinite, (30...300).contains(height) else {
            throw DataServiceError.invalidInput("Enter a height between 30 and 300 centimetres.")
        }
        guard weight.isFinite, (1...700).contains(weight) else {
            throw DataServiceError.invalidInput("Enter a weight between 1 and 700 kilograms.")
        }
        return Self(firstName: name, age: age, sex: sex, height: height, weight: weight)
    }
}
