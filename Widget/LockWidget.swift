import SwiftUI
import UIKit
import WidgetKit

struct LockEntry: TimelineEntry {
    let date: Date
    let battery: Double
    let freeGB: Double
}

struct LockProvider: TimelineProvider {
    private func current() -> LockEntry {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let free = Double(values?.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000
        return LockEntry(date: .now, battery: Double(max(UIDevice.current.batteryLevel, 0)), freeGB: free)
    }

    func placeholder(in context: Context) -> LockEntry { LockEntry(date: .now, battery: 0.8, freeGB: 100) }

    func getSnapshot(in context: Context, completion: @escaping (LockEntry) -> Void) {
        completion(current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LockEntry>) -> Void) {
        let entry = current()
        completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(15 * 60))))
    }
}

struct LockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LockEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: entry.battery) {
                Image(systemName: "battery.100")
            } currentValueLabel: {
                Text("\(Int(entry.battery * 100))")
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("סוללה \(Int(entry.battery * 100))%", systemImage: "battery.100")
                Gauge(value: entry.battery) { EmptyView() }.gaugeStyle(.accessoryLinear)
                Text("פנוי \(Int(entry.freeGB)) GB").font(.caption)
            }
        case .accessoryInline:
            Label("סוללה \(Int(entry.battery * 100))% · פנוי \(Int(entry.freeGB)) GB", systemImage: "battery.100")
        default:
            VStack(spacing: 6) {
                Image(systemName: "iphone").font(.largeTitle)
                Text("סוללה \(Int(entry.battery * 100))%").font(.headline)
                Text("פנוי \(Int(entry.freeGB)) GB").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct ShowcaseLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ShowcaseLockWidget", provider: LockProvider()) { entry in
            LockWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("מצב המכשיר")
        .description("סוללה ואחסון פנוי במסך הנעול ובמסך הבית")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

// MARK: - Launcher widget: tap a tile to open that screen directly

private struct Shortcut: Identifiable {
    let name: String
    let icon: String
    let screen: String
    var id: String { screen }
}

private let shortcuts = [
    Shortcut(name: "מצלמה", icon: "camera.aperture", screen: "camera"),
    Shortcut(name: "וידאו", icon: "video.fill", screen: "video"),
    Shortcut(name: "זיהוי", icon: "text.viewfinder", screen: "scan"),
    Shortcut(name: "מדידה", icon: "ruler", screen: "ar"),
    Shortcut(name: "שמע", icon: "waveform", screen: "audio"),
    Shortcut(name: "תנועה", icon: "figure.walk", screen: "motion"),
]

struct LauncherEntry: TimelineEntry {
    let date: Date
}

struct LauncherProvider: TimelineProvider {
    func placeholder(in context: Context) -> LauncherEntry { LauncherEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (LauncherEntry) -> Void) {
        completion(LauncherEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LauncherEntry>) -> Void) {
        completion(Timeline(entries: [LauncherEntry(date: .now)], policy: .never))
    }
}

struct LauncherView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "camera.aperture").font(.title)
                .widgetURL(URL(string: "showcase://camera"))
        case .accessoryRectangular:
            Label("פתח מצלמה", systemImage: "camera.aperture").font(.headline)
                .widgetURL(URL(string: "showcase://camera"))
        case .systemSmall:
            VStack(spacing: 6) {
                Image(systemName: "camera.aperture").font(.largeTitle)
                Text("מצלמה").font(.headline)
            }
            .widgetURL(URL(string: "showcase://camera"))
        default:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                ForEach(shortcuts) { item in
                    Link(destination: URL(string: "showcase://\(item.screen)")!) {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.title2)
                            Text(item.name).font(.caption)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}

struct ShowcaseLauncherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ShowcaseLauncherWidget", provider: LauncherProvider()) { _ in
            LauncherView().containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("קיצורים")
        .description("פתיחה ישירה של מסך באפליקציה")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall, .systemMedium])
    }
}
