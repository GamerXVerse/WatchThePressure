import FirebaseAuth
import Foundation

/// Avoid exposing raw backend errors or confirming whether an account exists during login.
enum AuthErrorMessage {
    static func message(for error: Error) -> String {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain,
              let code = AuthErrorCode(rawValue: nsError.code) else {
            return "Authentication could not be completed. Please try again."
        }
        switch code {
        case .invalidEmail:
            return "Enter a valid email address."
        case .wrongPassword, .userNotFound, .invalidCredential:
            return "Unable to sign in with those credentials. Check your email and password."
        case .emailAlreadyInUse:
            return "Unable to create this account. Try logging in or use a different email address."
        case .weakPassword:
            return "Choose a stronger password that meets this project's password policy."
        case .networkError:
            return "Check your internet connection and try again."
        case .tooManyRequests:
            return "Too many attempts. Please wait and try again."
        case .userDisabled:
            return "This account is unavailable. Contact support."
        case .operationNotAllowed:
            return "Email/password authentication is unavailable. Enable it in the Firebase console."
        default:
            return "Authentication could not be completed. Please try again."
        }
    }
}
