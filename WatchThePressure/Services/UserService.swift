import FirebaseFirestore
import Foundation

@MainActor
protocol UserServicing {
    func fetchProfile() async throws -> UserProfile?
    func createProfile(_ input: ProfileInput) async throws -> UserProfile
    func updateProfile(_ input: ProfileInput) async throws -> UserProfile
}

@MainActor
final class UserService: UserServicing {
    private let context: UserDataContext

    init(context: UserDataContext) { self.context = context }

    func fetchProfile() async throws -> UserProfile? {
        let uid = try context.requireUID()
        // A cache miss/offline read must never incorrectly trigger onboarding.
        let snapshot = try await context.userDocument(uid: uid).getDocument(source: .server)
        try context.verifySession(uid)
        guard snapshot.exists else { return nil }
        do {
            let profile = try snapshot.data(as: UserProfile.self)
            guard profile.uid == uid, profile.schemaVersion == 1,
                  profile.heightUnit == "cm", profile.weightUnit == "kg" else {
                throw DataServiceError.invalidStoredData
            }
            _ = try ProfileInput(firstName: profile.firstName, age: profile.age,
                                 sex: profile.sex, height: profile.height, weight: profile.weight).validated()
            return profile
        } catch {
            throw DataServiceError.invalidStoredData
        }
    }

    func createProfile(_ input: ProfileInput) async throws -> UserProfile {
        let input = try input.validated()
        let uid = try context.requireUID()
        let document = context.userDocument(uid: uid)
        var data = fields(input)
        data["uid"] = uid
        data["createdAt"] = FieldValue.serverTimestamp()
        // Transactions require server connectivity and avoid queued offline onboarding
        // writes. Retrying after an uncertain outcome never overwrites an existing profile.
        _ = try await context.database.runTransaction { transaction, errorPointer in
            do {
                let snapshot = try transaction.getDocument(document)
                if !snapshot.exists { transaction.setData(data, forDocument: document) }
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
        try context.verifySession(uid)
        guard let profile = try await fetchProfile() else { throw DataServiceError.missingProfile }
        try context.verifySession(uid)
        guard profile.uid == uid else { throw DataServiceError.sessionChanged }
        return profile
    }

    func updateProfile(_ input: ProfileInput) async throws -> UserProfile {
        let input = try input.validated()
        let uid = try context.requireUID()
        let document = context.userDocument(uid: uid)
        let data = fields(input)
        _ = try await context.database.runTransaction { transaction, errorPointer in
            do {
                guard try transaction.getDocument(document).exists else {
                    errorPointer?.pointee = DataServiceError.missingProfile as NSError
                    return nil
                }
                // Preserve UID, createdAt and unrelated future fields.
                transaction.updateData(data, forDocument: document)
            } catch { errorPointer?.pointee = error as NSError }
            return nil
        }
        try context.verifySession(uid)
        guard let profile = try await fetchProfile() else { throw DataServiceError.missingProfile }
        try context.verifySession(uid)
        guard profile.uid == uid else { throw DataServiceError.sessionChanged }
        return profile
    }

    private func fields(_ input: ProfileInput) -> [String: Any] {
        ["firstName": input.firstName, "age": input.age, "sex": input.sex.rawValue,
         "height": input.height, "weight": input.weight, "heightUnit": "cm",
         "weightUnit": "kg", "schemaVersion": 1, "updatedAt": FieldValue.serverTimestamp()]
    }
}
