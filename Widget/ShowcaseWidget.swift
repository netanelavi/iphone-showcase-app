import ActivityKit
import SwiftUI
import WidgetKit

@main
struct ShowcaseWidgetBundle: WidgetBundle {
    var body: some Widget {
        ShotLiveActivity()
        ShowcaseLockWidget()
        ShowcaseLauncherWidget()
    }
}

struct ShotLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShotAttributes.self) { context in
            // Lock screen and banner presentation.
            HStack {
                Image(systemName: "camera.fill").font(.title2)
                VStack(alignment: .leading) {
                    Text("\(context.state.count) צילומים").font(.headline)
                    Text("ISO \(context.state.iso) · \(context.state.shutter)")
                        .font(.subheadline)
                }
                Spacer()
                SessionTimer(startedAt: context.attributes.startedAt)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("\(context.state.count)", systemImage: "camera.fill")
                        .font(.title2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    SessionTimer(startedAt: context.attributes.startedAt)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("ISO \(context.state.iso) · \(context.state.shutter)")
                }
            } compactLeading: {
                Image(systemName: "camera.fill").foregroundStyle(.yellow)
            } compactTrailing: {
                Text("\(context.state.count)").monospacedDigit()
            } minimal: {
                Text("\(context.state.count)").monospacedDigit()
            }
        }
    }
}

/// Counts up on its own, without updates from the app.
private struct SessionTimer: View {
    let startedAt: Date

    var body: some View {
        Text(startedAt, style: .timer)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 64)
    }
}
