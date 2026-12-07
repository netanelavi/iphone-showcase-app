import SwiftUI

@main
struct ShowcaseApp: App {
    #if PAID
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
                .onContinueUserActivity("app.showcase.openCamera") { _ in
                    Router.shared.path = [.camera]
                }
                .onOpenURL { url in
                    if let name = url.host, let feature = Feature(rawValue: name) {
                        Router.shared.path = [feature]
                    }
                }
        }
    }
}

struct HomeView: View {
    @ObservedObject private var router = Router.shared

    var body: some View {
        NavigationStack(path: $router.path) {
            List {
                ForEach(FeatureGroup.all) { group in
                    Section(group.title) {
                        ForEach(group.items) { feature in
                            NavigationLink(value: feature) {
                                Label(feature.title, systemImage: feature.icon)
                            }
                        }
                    }
                }
                Section("מסך נעול וכפתורים") {
                    Label("Camera Control: פותח ומצלם במסך המצלמה", systemImage: "camera.shutter.button")
                    Label("Dynamic Island: מונה צילומים אחרי יציאה מהאפליקציה", systemImage: "capsule.portrait")
                    Label("כפתור הפעולה: הגדרות, כפתור הפעולה, קיצור, \"פתח מצלמה מקצועית\"", systemImage: "button.programmable")
                }
                #if !PAID
                Section("חסום בחשבון חינמי (קיים במהדורת Paid)") {
                    ForEach(["NFC", "התראות Push", "Siri", "iCloud", "Wallet", "WeatherKit", "שם רשת Wi-Fi"], id: \.self) {
                        Text($0).foregroundStyle(.secondary)
                    }
                }
                #endif
            }
            .navigationTitle("הדגמת יכולות")
            .navigationDestination(for: Feature.self) { $0.destination }
        }
    }
}
