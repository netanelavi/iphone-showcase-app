import ARKit
import RealityKit
import RoomPlan
import SwiftUI

enum ARMode: String, CaseIterable, Identifiable {
    case measure = "מדידה"
    case place = "אובייקטים"
    case mesh = "רשת LiDAR"
    var id: Self { self }
}

struct ARDemoView: View {
    @State private var mode: ARMode = .measure
    @State private var text = "הקש על משטח כדי למדוד"
    @State private var clearTick = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            ARContainer(mode: mode, text: $text, clearTick: clearTick)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                Text(text)
                    .font(.headline)
                    .padding(8)
                    .background(.black.opacity(0.6), in: Capsule())
                Picker("מצב", selection: $mode) {
                    ForEach(ARMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Button("נקה") { clearTick += 1 }
            }
            .padding()
        }
        .navigationTitle("AR")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: mode) { _, newMode in
            switch newMode {
            case .measure: text = "הקש על משטח כדי למדוד"
            case .place: text = "הקש על משטח כדי להציב אובייקט"
            case .mesh: text = "הזז את הטלפון וראה את רשת החדר"
            }
        }
    }
}

struct ARContainer: UIViewRepresentable {
    let mode: ARMode
    @Binding var text: String
    let clearTick: Int

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        view.session.run(config)
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator,
                                                         action: #selector(Coordinator.tap(_:))))
        context.coordinator.view = view
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        let coordinator = context.coordinator
        let binding = $text
        coordinator.onText = { newText in binding.wrappedValue = newText }
        coordinator.mode = mode
        if mode == .mesh {
            view.debugOptions.insert(.showSceneUnderstanding)
        } else {
            view.debugOptions.remove(.showSceneUnderstanding)
        }
        if coordinator.clearTick != clearTick {
            coordinator.clearTick = clearTick
            coordinator.clear()
        }
    }

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        view.session.pause()
    }

    final class Coordinator: NSObject {
        weak var view: ARView?
        var mode: ARMode = .measure
        var onText: (String) -> Void = { _ in }
        var clearTick = 0
        private var points: [SIMD3<Float>] = []
        private var anchors: [AnchorEntity] = []
        private var placed = 0

        func clear() {
            for anchor in anchors { view?.scene.removeAnchor(anchor) }
            anchors = []
            points = []
            placed = 0
        }

        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view else { return }
            let location = gesture.location(in: view)
            guard let hit = view.raycast(from: location, allowing: .estimatedPlane, alignment: .any).first else {
                onText("לא נמצא משטח, הזז את הטלפון")
                return
            }
            let column = hit.worldTransform.columns.3
            let position = SIMD3<Float>(column.x, column.y, column.z)
            switch mode {
            case .measure: measure(at: position, in: view)
            case .place: place(at: position, in: view)
            case .mesh: break
            }
        }

        private func measure(at position: SIMD3<Float>, in view: ARView) {
            if points.count >= 2 { clear() }
            let dot = ModelEntity(mesh: .generateSphere(radius: 0.008),
                                  materials: [SimpleMaterial(color: .yellow, isMetallic: false)])
            let anchor = AnchorEntity(world: position)
            anchor.addChild(dot)
            view.scene.addAnchor(anchor)
            anchors.append(anchor)
            points.append(position)

            guard points.count == 2 else {
                onText("הקש על נקודה שנייה")
                return
            }
            let a = points[0], b = points[1]
            let length = simd_distance(a, b)
            let middle = (a + b) / 2
            let line = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.003, 0.003, max(length, 0.001))),
                                   materials: [SimpleMaterial(color: .white, isMetallic: false)])
            let lineAnchor = AnchorEntity(world: middle)
            lineAnchor.addChild(line)
            view.scene.addAnchor(lineAnchor)
            line.look(at: b, from: middle, relativeTo: nil)
            anchors.append(lineAnchor)
            onText(String(format: "%.1f ס״מ", length * 100))
        }

        private func place(at position: SIMD3<Float>, in view: ARView) {
            let colors: [UIColor] = [.systemRed, .systemBlue, .systemGreen, .systemOrange, .systemPurple]
            let material = SimpleMaterial(color: colors[placed % colors.count], isMetallic: placed % 2 == 0)
            let model: ModelEntity
            if placed % 2 == 0 {
                model = ModelEntity(mesh: .generateBox(size: 0.1, cornerRadius: 0.01), materials: [material])
            } else {
                model = ModelEntity(mesh: .generateSphere(radius: 0.06), materials: [material])
            }
            model.position.y = 0.06
            let anchor = AnchorEntity(world: position)
            anchor.addChild(model)
            view.scene.addAnchor(anchor)
            anchors.append(anchor)
            placed += 1
            onText("הוצבו \(placed)")
        }
    }
}

struct RoomScanView: View {
    @State private var stop = false

    var body: some View {
        Group {
            if RoomCaptureSession.isSupported {
                ZStack(alignment: .bottom) {
                    RoomCaptureContainer(stop: stop).ignoresSafeArea()
                    Button("סיום סריקה") { stop = true }
                        .buttonStyle(.borderedProminent)
                        .padding()
                }
            } else {
                Text("סריקת חדר דורשת LiDAR").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("סריקת חדר")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct RoomCaptureContainer: UIViewRepresentable {
    let stop: Bool

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.captureSession.run(configuration: RoomCaptureSession.Configuration())
        return view
    }

    func updateUIView(_ view: RoomCaptureView, context: Context) {
        if stop { view.captureSession.stop() }
    }

    static func dismantleUIView(_ view: RoomCaptureView, coordinator: ()) {
        view.captureSession.stop()
    }
}
