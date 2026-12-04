import FirebaseFirestore
import Foundation

enum DataServiceError: LocalizedError {
    case unauthenticated
    case sessionChanged
    case invalidInput(String)
    case missingProfile
    case invalidStoredData

    var errorDescription: String? {
        switch self {
        case .unauthenticated: "Please log in before accessing your account data."
        case .sessionChanged: "Your account changed. Please try again from the current account."
        case .invalidInput(let message): message
        case .missingProfile: "Your profile is missing. Complete onboarding to continue."
        case .invalidStoredData: "Your saved data could not be read. Please retry or contact support."
        }
    }
}

enum DataErrorMessage {
    static func message(for error: Error) -> String {
        if let error = error as? DataServiceError { return error.localizedDescription }
        let error = error as NSError
        if error.domain == FirestoreErrorDomain,
           let code = FirestoreErrorCode.Code(rawValue: error.code) {
            switch code {
            case .unauthenticated:
                return "Your session needs to be refreshed. Please log out and log in again."
            case .permissionDenied:
                return "Your data could not be accessed. Check that the current Firestore rules are published, then retry."
            case .unavailable, .deadlineExceeded:
                return "Could not reach the server. Check your internet connection and retry."
            default: break
            }
        }
        if error.domain == NSURLErrorDomain {
            return "Could not reach the server. Check your internet connection and retry."
        }
        return "Your data could not be saved or loaded. Please retry."
    }
}
