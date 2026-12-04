import UserNotifications

enum RecordingNotifications {
    nonisolated static let prefix = "wtp.example-recording."

    static func requestPermission() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func schedule(id: UUID, category: BPResearchCategory, due: Date) async throws {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard !Task.isCancelled, settings.authorizationStatus == .authorized ||
                settings.authorizationStatus == .provisional else { return }
        let delay = due.timeIntervalSinceNow
        guard delay > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(category.exampleLabel) example reading"
        content.body = "This was a prerecorded example, not your blood pressure."
        content.sound = .default
        let key = prefix + id.uuidString
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delay), repeats: false)
        try await center.add(UNNotificationRequest(identifier: key, content: content, trigger: trigger))
        if Task.isCancelled { cancel(id) }
    }

    static func cancel(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [prefix + id.uuidString])
    }
}
