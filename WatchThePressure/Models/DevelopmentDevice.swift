import Foundation

/// Local development descriptor, never a discovered or paired hardware device.
enum DevelopmentDevice {
    nonisolated static let id = "development-simulator"
    nonisolated static let displayName = "Simulated development device"

    /// Local timestamps describe creating this in-memory representation. A later
    /// DeviceService write must use its existing server timestamp behavior instead.
    static func representation(at date: Date = .now) -> Device {
        Device(deviceId: id, status: .registered, firmwareVersion: nil, lastSeen: nil,
               source: .simulated, schemaVersion: 1, createdAt: date, updatedAt: date)
    }
}
