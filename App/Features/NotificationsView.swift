import SwiftUI
import UserNotifications

/// Shows banners even while the app is open.
final class ForegroundNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ForegroundNotifications()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

struct NotificationsView: View {
    @State private var status = "לא נבדק"
    @State private var seconds = 5.0
    @State private var title = "תזכורת מהדגמת יכולות"

    var body: some View {
        List {
            Section("הרשאה") {
                StatRow(title: "מצב", value: status)
                Button("בקש הרשאה") { Task { await request() } }
            }
            Section("התראה מקומית") {
                TextField("כותרת", text: $title)
                Stepper("בעוד \(Int(seconds)) שניות", value: $seconds, in: 1...60)
                Button("תזמן") { Task { await schedule() } }
                Text("אפשר לצאת מהאפליקציה ולחכות. ההתראה תגיע גם במסך נעול").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("התראות")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            UNUserNotificationCenter.current().delegate = ForegroundNotifications.shared
            await refresh()
        }
    }

    private func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: status = "מאושר"
        case .denied: status = "נדחה"
        default: status = "לא נבדק"
        }
    }

    private func request() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await refresh()
    }

    private func schedule() async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "ההתראה הזו תוזמנה מהאפליקציה"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
