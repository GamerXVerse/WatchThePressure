import FirebaseFirestore
import Foundation

/// Exact Firestore timestamp and ID ordering cursor; scoped to the authenticated owner.
struct MeasurementCursor: Sendable {
    let ownerUID: String
    let seconds: Int64
    let nanoseconds: Int32
    let measurementId: String
}
struct MeasurementPage: Sendable {
    let ownerUID: String
    let measurements: [Measurement]
    let nextCursor: MeasurementCursor?
    let hasMore: Bool
    let invalidCount: Int
}
struct MeasurementFeed: Sendable {
    let ownerUID: String
    let measurements: [Measurement]
    let isFromCache: Bool
    let pendingCount: Int
    let invalidCount: Int
    let nextCursor: MeasurementCursor?
    let hasMore: Bool
    init(ownerUID: String, measurements: [Measurement], isFromCache: Bool, pendingCount: Int,
         invalidCount: Int, nextCursor: MeasurementCursor? = nil, hasMore: Bool = false) {
        self.ownerUID = ownerUID; self.measurements = measurements; self.isFromCache = isFromCache
        self.pendingCount = pendingCount; self.invalidCount = invalidCount
        self.nextCursor = nextCursor; self.hasMore = hasMore
    }
}

/// Owns exactly one SDK listener. Cancellation and release both remove it.
@MainActor
final class MeasurementObservation {
    let updates: AsyncThrowingStream<MeasurementFeed, Error>
    private var listener: ListenerRegistration?
    private let continuation: AsyncThrowingStream<MeasurementFeed, Error>.Continuation

    init(updates: AsyncThrowingStream<MeasurementFeed, Error>,
         continuation: AsyncThrowingStream<MeasurementFeed, Error>.Continuation) {
        self.updates = updates
        self.continuation = continuation
    }
    func attach(_ listener: ListenerRegistration) { self.listener = listener }
    func cancel() {
        listener?.remove()
        listener = nil
        continuation.finish()
    }
    deinit { listener?.remove() }
}

@MainActor
protocol MeasurementServicing {
    func saveMeasurement(_ measurement: Measurement) async throws -> Measurement
    func fetchMeasurements() async throws -> [Measurement]
    func fetchMeasurementPage(after cursor: MeasurementCursor?) async throws -> MeasurementPage
    func fetchLatestMeasurement() async throws -> Measurement?
    func observeMeasurements() throws -> MeasurementObservation
}

@MainActor
final class MeasurementService: MeasurementServicing {
    static let liveLimit = 100
    static let pageSize = 50
    private let context: UserDataContext
    init(context: UserDataContext) { self.context = context }

    func saveMeasurement(_ measurement: Measurement) async throws -> Measurement {
        try MeasurementValidation.validate(measurement)
        guard measurement.source == .simulated else {
            throw DataServiceError.invalidInput("Physical-device ingestion is not configured. Only simulated development samples can be saved.")
        }
        let uid = try context.requireUID()
        let document = collection(uid).document(measurement.id)
        var data = payload(measurement)
        data["createdAt"] = FieldValue.serverTimestamp()
        let expected = payload(measurement)
        _ = try await context.database.runTransaction { transaction, errorPointer in
            do {
                let snapshot = try transaction.getDocument(document)
                if snapshot.exists {
                    guard var existing = snapshot.data() else {
                        errorPointer?.pointee = DataServiceError.invalidStoredData as NSError
                        return nil
                    }
                    existing.removeValue(forKey: "createdAt")
                    guard NSDictionary(dictionary: existing).isEqual(to: expected) else {
                        errorPointer?.pointee = DataServiceError.invalidInput("A different measurement already uses this ID. It cannot be overwritten.") as NSError
                        return nil
                    }
                } else {
                    transaction.setData(data, forDocument: document)
                }
            } catch { errorPointer?.pointee = error as NSError }
            return nil
        }
        try context.verifySession(uid)
        let snapshot = try await document.getDocument(source: .server)
        try context.verifySession(uid)
        return try decode(snapshot)
    }

    func fetchMeasurements() async throws -> [Measurement] {
        let uid = try context.requireUID()
        let snapshot = try await orderedQuery(uid).limit(to: Self.liveLimit).getDocuments(source: .server)
        try context.verifySession(uid)
        // Explicit reads propagate corrupt data instead of silently claiming a full history.
        return try snapshot.documents.map(decode)
    }

    func fetchMeasurementPage(after cursor: MeasurementCursor?) async throws -> MeasurementPage {
        let uid = try context.requireUID()
        var query = orderedQuery(uid).limit(to: Self.pageSize)
        if let cursor {
            guard cursor.ownerUID == uid else { throw DataServiceError.sessionChanged }
            try UserDataContext.validateDocumentID(cursor.measurementId)
            guard (-62_135_596_800...253_402_300_799).contains(cursor.seconds),
                  (0..<1_000_000_000).contains(cursor.nanoseconds) else { throw DataServiceError.invalidStoredData }
            query = query.start(after: [Timestamp(seconds: cursor.seconds, nanoseconds: cursor.nanoseconds), cursor.measurementId])
        }
        let snapshot = try await query.getDocuments(source: .server)
        try context.verifySession(uid)
        var records: [Measurement] = []
        var invalidCount = 0
        for document in snapshot.documents {
            do { records.append(try decode(document)) } catch { invalidCount += 1 }
        }
        return MeasurementPage(ownerUID: uid, measurements: records, nextCursor: try pageCursor(snapshot, uid: uid),
                               hasMore: snapshot.documents.count == Self.pageSize, invalidCount: invalidCount)
    }

    func fetchLatestMeasurement() async throws -> Measurement? {
        let uid = try context.requireUID()
        let snapshot = try await orderedQuery(uid).limit(to: 1).getDocuments(source: .server)
        try context.verifySession(uid)
        return try snapshot.documents.first.map(decode)
    }

    func observeMeasurements() throws -> MeasurementObservation {
        let uid = try context.requireUID()
        let pair = AsyncThrowingStream<MeasurementFeed, Error>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let observation = MeasurementObservation(updates: pair.stream, continuation: pair.continuation)
        pair.continuation.onTermination = { [weak observation] _ in
            Task { @MainActor [weak observation] in observation?.cancel() }
        }
        let listener = orderedQuery(uid).limit(to: Self.liveLimit).addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try self.context.verifySession(uid)
                    if let error { throw error }
                    guard let snapshot else { throw DataServiceError.invalidStoredData }
                    var measurements: [Measurement] = []
                    var invalidCount = 0
                    var pendingCount = 0
                    for document in snapshot.documents {
                        if document.metadata.hasPendingWrites { pendingCount += 1; continue }
                        do { measurements.append(try self.decode(document)) }
                        catch { invalidCount += 1 }
                    }
                    pair.continuation.yield(MeasurementFeed(ownerUID: uid, measurements: measurements,
                        isFromCache: snapshot.metadata.isFromCache, pendingCount: pendingCount, invalidCount: invalidCount, nextCursor: try self.pageCursor(snapshot, uid: uid),
                        hasMore: snapshot.documents.count == Self.liveLimit))
                } catch { pair.continuation.finish(throwing: error) }
            }
        }
        observation.attach(listener)
        return observation
    }

    private func collection(_ uid: String) -> CollectionReference {
        context.userDocument(uid: uid).collection("measurements")
    }
    private func orderedQuery(_ uid: String) -> Query {
        collection(uid).order(by: "timestamp", descending: true).order(by: FieldPath.documentID(), descending: true)
    }
    private func pageCursor(_ snapshot: QuerySnapshot, uid: String) throws -> MeasurementCursor? {
        guard let last = snapshot.documents.last else { return nil }
        guard let timestamp = last.get("timestamp") as? Timestamp else { throw DataServiceError.invalidStoredData }
        return MeasurementCursor(ownerUID: uid, seconds: timestamp.seconds, nanoseconds: timestamp.nanoseconds,
                                 measurementId: last.documentID)
    }
    private func decode(_ snapshot: DocumentSnapshot) throws -> Measurement {
        do {
            let measurement = try snapshot.data(as: Measurement.self)
            try MeasurementValidation.validate(measurement)
            guard measurement.id == snapshot.documentID,
                  measurement.createdAt.timeIntervalSince1970.isFinite else {
                throw DataServiceError.invalidStoredData
            }
            return measurement
        } catch { throw DataServiceError.invalidStoredData }
    }
    private func payload(_ measurement: Measurement) -> [String: Any] {
        ["measurementId": measurement.id, "deviceId": measurement.deviceId,
         "timestamp": canonicalTimestamp(measurement.timestamp), "source": measurement.source.rawValue,
         "signalQuality": measurement.signalQuality?.rawValue as Any? ?? NSNull(),
         "metrics": measurement.metrics.mapValues { ["value": $0.value, "unit": $0.unit] as [String: Any] },
         "metricKeys": measurement.metrics.keys.sorted(), "schemaVersion": measurement.schemaVersion]
    }
    private func canonicalTimestamp(_ date: Date) -> Timestamp {
        // Firestore stores microseconds. Canonicalize for stable retry equality/readback.
        let micros = Int64((date.timeIntervalSince1970 * 1_000_000).rounded())
        var seconds = micros / 1_000_000
        var remainder = micros % 1_000_000
        if remainder < 0 { seconds -= 1; remainder += 1_000_000 }
        return Timestamp(seconds: seconds, nanoseconds: Int32(remainder * 1_000))
    }
}
