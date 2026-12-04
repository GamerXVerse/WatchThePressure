import Foundation

/// Identity only; this is deliberately separate from the future Firestore user profile.
struct AuthUser: Identifiable, Equatable, Sendable {
    let id: String // Firebase Authentication UID, never an email-based document ID.
    let email: String?
}

enum AuthSession: Equatable {
    case restoring
    case signedOut
    case signedIn(AuthUser)
}
