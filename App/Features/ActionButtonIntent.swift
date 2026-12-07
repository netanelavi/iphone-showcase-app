import AppIntents

/// Appears in Shortcuts, so it can be assigned to the Action Button.
struct OpenCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "פתח מצלמה מקצועית"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Router.shared.path = [.camera]
        return .result()
    }
}

struct ShowcaseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCameraIntent(),
            phrases: ["Open camera in \(.applicationName)"],
            shortTitle: "מצלמה מקצועית",
            systemImageName: "camera.aperture"
        )
    }
}
