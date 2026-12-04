import Combine
import Foundation

/// One older page replaces the previous page; memory never grows with total history.
@MainActor
final class MeasurementHistoryViewModel: ObservableObject {
    @Published private(set) var page: MeasurementPage?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    private let service: any MeasurementServicing
    private let uid: String
    private var requestID = UUID()

    init(uid: String, service: any MeasurementServicing) { self.uid = uid; self.service = service }
    func loadOlder(after cursor: MeasurementCursor) async {
        guard !isLoading else { return }
        let token = requestID
        isLoading = true
        errorMessage = nil
        defer { if requestID == token { isLoading = false } }
        do {
            guard cursor.ownerUID == uid else { throw DataServiceError.sessionChanged }
            let result = try await service.fetchMeasurementPage(after: cursor)
            guard requestID == token, !Task.isCancelled else { return }
            guard result.ownerUID == uid else { throw DataServiceError.sessionChanged }
            page = result
        } catch {
            if requestID == token, !Task.isCancelled { errorMessage = DataErrorMessage.message(for: error) }
        }
    }
    func reset() {
        requestID = UUID()
        page = nil
        isLoading = false
        errorMessage = nil
    }
}
