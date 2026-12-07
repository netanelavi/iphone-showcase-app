import SwiftUI
import WidgetKit

struct LockEntry: TimelineEntry {
    let date: Date
}

struct LockProvider: TimelineProvider {
    func placeholder(in context: Context) -> LockEntry { LockEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (LockEntry) -> Void) {
        completion(LockEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LockEntry>) -> Void) {
        completion(Timeline(entries: [LockEntry(date: .now)], policy: .never))
    }
}

struct LockWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "camera.aperture").font(.title)
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("Showcase", systemImage: "camera.aperture").font(.headline)
                Text(Date(), style: .time).font(.subheadline)
            }
        case .accessoryInline:
            Label("Showcase", systemImage: "camera.aperture")
        default:
            VStack {
                Image(systemName: "camera.aperture").font(.largeTitle)
                Text("Showcase")
            }
        }
    }
}

struct ShowcaseLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ShowcaseLockWidget", provider: LockProvider()) { _ in
            LockWidgetView().containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Showcase")
        .description("קיצור לאפליקציה במסך הנעול ובמסך הבית")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}
