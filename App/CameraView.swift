import SwiftUI

struct CameraView: View {
    @StateObject private var camera = CameraModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 12) {
            CameraPreview(session: camera.session, onShutter: camera.capture)
                .overlay(alignment: .topLeading) { HistogramView(bins: camera.histogram) }
                .overlay(alignment: .bottom) { readout }

            Picker("עדשה", selection: $camera.lens) {
                ForEach(Lens.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            controls

            HStack {
                Toggle("RAW", isOn: $camera.rawEnabled).toggleStyle(.button)
                Spacer()
                Button(action: camera.capture) {
                    Circle().fill(.white).frame(width: 68, height: 68)
                }
                .accessibilityLabel("צלם")
                Spacer()
                Button("סיום") { camera.endActivity() }
                    .disabled(camera.shotCount == 0)
            }
        }
        .padding(.horizontal)
        .navigationTitle("מצלמה")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: camera.start)
        .onDisappear(perform: camera.stop)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { camera.start() }
        }
        .alert(camera.message ?? "", isPresented: Binding(
            get: { camera.message != nil },
            set: { if !$0 { camera.message = nil } }
        )) {
            Button("אישור", role: .cancel) {}
        }
    }

    private var readout: some View {
        Text("ISO \(camera.isoValue) · \(camera.shutterText) · \(camera.shotCount) צילומים")
            .font(.footnote.monospacedDigit())
            .padding(6)
            .background(.black.opacity(0.5), in: Capsule())
            .padding(8)
    }

    private var controls: some View {
        VStack(spacing: 4) {
            ControlRow(title: "חשיפה ידנית", isOn: $camera.settings.manualExposure) {
                LabeledSlider(label: "ISO", value: $camera.settings.iso)
                LabeledSlider(label: "תריס", value: $camera.settings.shutter)
            }
            ControlRow(title: "פוקוס ידני", isOn: $camera.settings.manualFocus) {
                LabeledSlider(label: "מרחק", value: $camera.settings.focus)
            }
            ControlRow(title: "איזון לבן ידני", isOn: $camera.settings.manualWhiteBalance) {
                LabeledSlider(label: "\(Int(camera.settings.temperature))K",
                              value: $camera.settings.temperature, range: 2500...9000)
            }
        }
    }
}

private struct ControlRow<Content: View>: View {
    let title: String
    @Binding var isOn: Bool
    @ViewBuilder let content: Content

    var body: some View {
        Toggle(title, isOn: $isOn)
        if isOn { content }
    }
}

private struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1

    var body: some View {
        HStack {
            Text(label).font(.caption.monospacedDigit()).frame(width: 52, alignment: .leading)
            Slider(value: $value, in: range)
        }
    }
}

private struct HistogramView: View {
    let bins: [CGFloat]

    var body: some View {
        Canvas { context, size in
            guard !bins.isEmpty else { return }
            let width = size.width / CGFloat(bins.count)
            for (index, value) in bins.enumerated() {
                let height = value * size.height
                let bar = CGRect(x: CGFloat(index) * width, y: size.height - height,
                                 width: width, height: height)
                context.fill(Path(bar), with: .color(.white.opacity(0.85)))
            }
        }
        // Dark on the left, bright on the right, regardless of the UI direction.
        .environment(\.layoutDirection, .leftToRight)
        .frame(width: 128, height: 64)
        .background(.black.opacity(0.4))
        .padding(8)
    }
}
