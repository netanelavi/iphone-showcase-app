import SwiftUI

@main
struct ShowcaseApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
        }
    }
}

struct HomeView: View {
    private let upcoming = ["תנועה וצעדים", "מיקרופון ותדרים", "LiDAR ומציאות רבודה"]

    var body: some View {
        NavigationStack {
            List {
                Section("מוכן") {
                    NavigationLink {
                        CameraView()
                    } label: {
                        Label("מצלמה מקצועית", systemImage: "camera.aperture")
                    }
                }
                Section("בהמשך") {
                    ForEach(upcoming, id: \.self) { Text($0).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("הדגמת יכולות")
        }
    }
}
