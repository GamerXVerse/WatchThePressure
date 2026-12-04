import FirebaseFirestore
import Foundation

@MainActor
protocol DeviceServicing {
    func fetchDevices() async throws -> [Device]
    func fetchDevice(id: String) async throws -> Device?
    func saveDevice(_ input: DeviceInput) async throws -> Device
}

/// Stores records only; no pairing, BLE permissions, firmware, or sensor capabilities.
@MainActor
final class DeviceService: DeviceServicing {
    private let context: UserDataContext
    init(context: UserDataContext) { self.context = context }

    func fetchDevices() async throws -> [Device] {
        let uid = try context.requireUID()
        let snapshot = try await context.userDocument(uid: uid).collection("devices")
            .getDocuments(source: .server)
        try context.verifySession(uid)
        return try snapshot.documents.map { try decode($0) }
            .sorted { $0.deviceId < $1.deviceId }
    }

    func fetchDevice(id: String) async throws -> Device? {
        try UserDataContext.validateDocumentID(id)
        let uid = try context.requireUID()
        let snapshot = try await context.userDocument(uid: uid).collection("devices")
            .document(id).getDocument(source: .server)
        try context.verifySession(uid)
        return snapshot.exists ? try decode(snapshot) : nil
    }

    func saveDevice(_ input: DeviceInput) async throws -> Device {
        try input.validate()
        let uid = try context.requireUID()
        let document = context.userDocument(uid: uid).collection("devices").document(input.deviceId)
        let data: [String: Any] = [
            "deviceId": input.deviceId, "status": input.status.rawValue,
            "source": input.source.rawValue, "schemaVersion": 1,
            "firmwareVersion": input.firmwareVersion as Any? ?? NSNull(),
            "lastSeen": input.lastSeen.map(Timestamp.init(date:)) as Any? ?? NSNull(),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        _ = try await context.database.runTransaction { transaction, errorPointer in
            do {
                let snapshot = try transaction.getDocument(document)
                if snapshot.exists {
                    transaction.updateData(data, forDocument: document)
                } else {
                    var newData = data
                    newData["createdAt"] = FieldValue.serverTimestamp()
                    transaction.setData(newData, forDocument: document)
                }
            } catch { errorPointer?.pointee = error as NSError }
            return nil
        }
        try context.verifySession(uid)
        guard let device = try await fetchDevice(id: input.deviceId) else {
            throw DataServiceError.invalidStoredData
        }
        try context.verifySession(uid)
        return device
    }

    private func decode(_ snapshot: DocumentSnapshot) throws -> Device {
        do {
            let device = try snapshot.data(as: Device.self)
            guard device.deviceId == snapshot.documentID, device.schemaVersion == 1 else {
                throw DataServiceError.invalidStoredData
            }
            return device
        } catch { throw DataServiceError.invalidStoredData }
    }
}
