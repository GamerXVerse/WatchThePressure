import FirebaseAuth
import FirebaseFirestore
import Foundation

/// One default Firestore database. Services derive paths from verified SDK identity,
/// never from an arbitrary caller-provided UID.
@MainActor
final class UserDataContext {
    let database: Firestore
    private let currentUID: () -> String?

    init(database: Firestore, currentUID: @escaping () -> String?) {
        self.database = database
        self.currentUID = currentUID
    }

    convenience init() {
        self.init(database: Firestore.firestore(), currentUID: { Auth.auth().currentUser?.uid })
    }

    func requireUID() throws -> String {
        guard let uid = currentUID() else { throw DataServiceError.unauthenticated }
        try Self.validateDocumentID(uid)
        return uid
    }

    func verifySession(_ uid: String) throws {
        guard currentUID() == uid else { throw DataServiceError.sessionChanged }
    }

    func userDocument(uid: String) -> DocumentReference {
        database.collection("users").document(uid)
    }

    static func validateDocumentID(_ id: String) throws {
        guard !id.isEmpty, id != ".", id != "..", !id.contains("/"),
              id.utf8.count <= 128,
              !(id.hasPrefix("__") && id.hasSuffix("__")) else {
            throw DataServiceError.invalidInput("The record identifier is invalid.")
        }
    }
}
