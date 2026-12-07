import PencilKit
import SwiftUI

struct DrawingCanvas: UIViewRepresentable {
    let clearTick: Int

    final class Coordinator {
        let picker = PKToolPicker()
        var clearTick = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .anyInput
        canvas.backgroundColor = .black
        canvas.overrideUserInterfaceStyle = .dark
        let picker = context.coordinator.picker
        DispatchQueue.main.async {
            picker.setVisible(true, forFirstResponder: canvas)
            picker.addObserver(canvas)
            canvas.becomeFirstResponder()
        }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        if context.coordinator.clearTick != clearTick {
            context.coordinator.clearTick = clearTick
            canvas.drawing = PKDrawing()
        }
    }
}

struct DrawView: View {
    @State private var clearTick = 0

    var body: some View {
        DrawingCanvas(clearTick: clearTick)
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("ציור")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("נקה") { clearTick += 1 }
            }
    }
}
