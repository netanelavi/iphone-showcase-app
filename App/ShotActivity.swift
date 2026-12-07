import ActivityKit
import Foundation

/// Owns the single Live Activity of the shooting session.
@MainActor
final class ShotActivity {
    private var activity: Activity<ShotAttributes>?

    /// Lets the non-isolated camera model create this as a stored property.
    nonisolated init() {}

    /// Starts the activity on the first shot and updates it afterwards.
    /// Returns a message for the user when the activity cannot be shown.
    func report(_ state: ShotAttributes.ContentState) async -> String? {
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity, activity.activityState == .active {
            await activity.update(content)
            return nil
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return "פעילויות בזמן אמת כבויות בהגדרות"
        }
        do {
            activity = try Activity.request(
                attributes: ShotAttributes(startedAt: .now),
                content: content
            )
            return nil
        } catch {
            return "Dynamic Island: \(error.localizedDescription)"
        }
    }

    func end() async {
        for running in Activity<ShotAttributes>.activities {
            await running.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
    }
}
