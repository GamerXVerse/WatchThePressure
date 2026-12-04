import Foundation

/// A stored record only. Status does not imply an active BLE connection.
struct Device: Codable, Equatable, Identifiable {
    var id: String { deviceId }
    let deviceId: String
    var status: DeviceStatus
    var firmwareVersion: String?
    var lastSeen: Date?
    let source: DeviceSource
    let schemaVersion: Int
    let createdAt: Date
    let updatedAt: Date
}

enum DeviceStatus: String, Codable, CaseIterable {
    case registered, inactive
}

enum DeviceSource: String, Codable {
    case simulated, physical
}

struct DeviceInput {
    let deviceId: String
    let status: DeviceStatus
    let firmwareVersion: String?
    let lastSeen: Date?
    let source: DeviceSource

    func validate() throws {
        try UserDataContext.validateDocumentID(deviceId)
        if let firmwareVersion {
            guard !firmwareVersion.isEmpty, firmwareVersion.utf8.count <= 100 else {
                throw DataServiceError.invalidInput("Firmware version must be 1–100 bytes when provided.")
            }
        }
        if let lastSeen, (!lastSeen.timeIntervalSince1970.isFinite
                         || !(-62_135_596_800...253_402_300_799).contains(lastSeen.timeIntervalSince1970)) {
            throw DataServiceError.invalidInput("The device's last-seen date is invalid.")
        }
    }
}
