import ARKit
import RealityKit
import SwiftUI

final class FaceModel: NSObject, ObservableObject, ARSessionDelegate {
    struct Row: Identifiable {
        let title: String
        let value: Float
        var id: String { title }
    }

    @Published var rows: [Row] = []
    private let shapes: [(String, ARFaceAnchor.BlendShapeLocation)] = [
        ("פה פתוח", .jawOpen),
        ("חיוך שמאל", .mouthSmileLeft),
        ("חיוך ימין", .mouthSmileRight),
        ("עין שמאל עצומה", .eyeBlinkLeft),
        ("עין ימין עצומה", .eyeBlinkRight),
        ("גבות למעלה", .browInnerUp),
        ("לחיים מנופחות", .cheekPuff),
    ]
    private var last = Date.distantPast

    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        guard Date().timeIntervalSince(last) > 0.1,
              let face = anchors.compactMap({ $0 as? ARFaceAnchor }).first else { return }
        last = Date()
        let values = shapes.map { Row(title: $0.0, value: face.blendShapes[$0.1]?.floatValue ?? 0) }
        DispatchQueue.main.async { self.rows = values }
    }
}

struct ARFaceView: View {
    @StateObject private var model = FaceModel()

    var body: some View {
        if ARFaceTrackingConfiguration.isSupported {
            VStack(spacing: 8) {
                FaceContainer(model: model)
                VStack(spacing: 6) {
                    ForEach(model.rows) { row in
                        HStack {
                            Text(row.title).frame(width: 130, alignment: .leading)
                            ProgressView(value: Double(min(max(row.value, 0), 1)))
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("מעקב פנים")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            Text("המכשיר לא תומך במעקב פנים").foregroundStyle(.secondary)
        }
    }
}

struct FaceContainer: UIViewRepresentable {
    let model: FaceModel

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero)
        view.session.delegate = model
        view.session.run(ARFaceTrackingConfiguration())
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {}

    static func dismantleUIView(_ view: ARView, coordinator: ()) {
        view.session.pause()
    }
}
