import ActivityKit
import Foundation

/// Data shared between the app and the widget extension for the Live Activity.
struct ShotAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var count: Int
        var iso: Int
        var shutter: String
    }

    var startedAt: Date
}
