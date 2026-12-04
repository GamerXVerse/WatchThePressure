import Foundation

/// Minimal reference only. No raw measurements, profile, UID or caller-supplied score.
/// Backend loads and authorizes the assessment using the authenticated UID, then
/// validates model/version/validity/provenance before selecting permitted context.
nonisolated struct HealthGuidanceContext: Codable, Equatable, Sendable {
    let assessmentId: String
}

/// Future server-controlled response, not proof that content is safe or validated.
nonisolated struct GuidanceResponse: Codable, Equatable, Sendable {
    let responseId: String
    let assessmentId: String
    let message: String
    let createdAt: Date
}

/// Future HealthGuidanceService calls an authenticated backend, never an LLM directly.
/// Backend owns ownership checks, context minimization, prompts and response controls.
nonisolated protocol HealthGuidanceProviding: Sendable {
    func sendMessage(message: String, context: HealthGuidanceContext) async throws -> GuidanceResponse
}

/// No network requests or generated recommendations; not wired into the current UI.
nonisolated struct UnconfiguredHealthGuidanceProvider: HealthGuidanceProviding {
    func sendMessage(message: String, context: HealthGuidanceContext) async throws -> GuidanceResponse {
        throw HealthGuidanceError.notConfigured
    }
}

nonisolated enum HealthGuidanceError: Error, LocalizedError {
    case notConfigured
    var errorDescription: String? { "Health Guidance is available after validated risk analysis is configured." }
}
