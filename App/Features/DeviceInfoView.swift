import SwiftUI
import UIKit

struct DeviceInfoView: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            List {
                Section("מכשיר") {
                    StatRow(title: "דגם", value: Self.machine)
                    StatRow(title: "iOS", value: UIDevice.current.systemVersion)
                    StatRow(title: "זיכרון", value: String(format: "%.1f GB", Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824))
                    StatRow(title: "ליבות", value: "\(ProcessInfo.processInfo.activeProcessorCount)")
                    StatRow(title: "זמן מאז הפעלה", value: Self.duration(ProcessInfo.processInfo.systemUptime))
                    StatRow(title: "אחסון פנוי", value: Self.freeStorage)
                }
                Section("סוללה ומצב") {
                    StatRow(title: "סוללה", value: Self.battery)
                    StatRow(title: "מצב חיסכון", value: ProcessInfo.processInfo.isLowPowerModeEnabled ? "פעיל" : "כבוי")
                    StatRow(title: "חום", value: Self.thermal)
                }
                Section("מסך") {
                    let screen = UIScreen.main
                    StatRow(title: "גודל", value: "\(Int(screen.bounds.width))×\(Int(screen.bounds.height)) נק׳")
                    StatRow(title: "פיקסלים", value: "\(Int(screen.nativeBounds.width))×\(Int(screen.nativeBounds.height))")
                    StatRow(title: "קצב רענון מרבי", value: "\(screen.maximumFramesPerSecond) Hz")
                    StatRow(title: "בהירות", value: "\(Int(screen.brightness * 100))%")
                }
            }
        }
        .navigationTitle("מידע על המכשיר")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true }
    }

    private static var machine: String {
        var info = utsname()
        uname(&info)
        return withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
        }
    }

    private static var battery: String {
        let device = UIDevice.current
        guard device.batteryLevel >= 0 else { return "לא זמין" }
        let state: String
        switch device.batteryState {
        case .charging: state = "נטען"
        case .full: state = "מלא"
        case .unplugged: state = "לא מחובר"
        default: state = ""
        }
        return "\(Int(device.batteryLevel * 100))% \(state)"
    }

    private static var thermal: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "תקין"
        case .fair: return "חם קלות"
        case .serious: return "חם"
        case .critical: return "קריטי"
        @unknown default: return "—"
        }
    }

    private static var freeStorage: String {
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let bytes = values?.volumeAvailableCapacityForImportantUsage else { return "—" }
        return String(format: "%.0f GB", Double(bytes) / 1_000_000_000)
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        return "\(hours / 24) ימים, \(hours % 24) שעות"
    }
}
