import UserNotifications

/// Where a reminder is left: the phone's own notifications, or nothing in a test.
protocol NoticeReminding {
    /// False when the person does not allow notifications.
    func schedule(id: String, title: String, at date: DateComponents) async -> Bool
    func cancel(id: String)
}

/// A notification on this phone. Nothing leaves it and no server knows of it.
struct PhoneReminders: NoticeReminding {
    func schedule(id: String, title: String, at date: DateComponents) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Aviso de la universidad"
        content.body = title
        content.sound = .default
        let request = UNNotificationRequest(identifier: "kapp.notice.\(id)", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false))
        return (try? await center.add(request)) != nil
    }

    func cancel(id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["kapp.notice.\(id)"])
    }
}
