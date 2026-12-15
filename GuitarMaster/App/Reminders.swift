import Foundation
import UserNotifications

/// One daily practice reminder (Arizona Fit style: a single repeating local notification).
enum Reminders {
    static let identifier = "daily-practice"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func schedule(hour: Int?, streak: Int) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let hour else { return }
        let content = UNMutableNotificationContent()
        content.title = "Time to play"
        content.body = ReminderText.body(streak: streak)
        content.sound = .default
        var when = DateComponents()
        when.hour = hour
        let request = UNNotificationRequest(identifier: identifier, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
        try? await center.add(request)
    }
}

enum ReminderText {
    static func body(streak: Int) -> String {
        switch streak {
        case 0: "Ten minutes with your guitar today?"
        case 1: "Keep it going — one day down."
        default: "\(streak)-day streak. Pick up the guitar and keep it alive."
        }
    }
}
