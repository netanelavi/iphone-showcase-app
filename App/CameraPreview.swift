import AVFoundation
import AVKit
import SwiftUI

/// Live preview. Also routes the hardware buttons (Camera Control, volume) to the shutter.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let onShutter: () -> Void

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspect
        let action = onShutter
        view.addInteraction(AVCaptureEventInteraction { event in
            if event.phase == .ended { action() }
        })
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}
