import AVFoundation
import SwiftUI

final class DualCameraModel: NSObject, ObservableObject {
    let supported = AVCaptureMultiCamSession.isMultiCamSupported
    @Published var message: String?

    let session = AVCaptureMultiCamSession()
    let backLayer: AVCaptureVideoPreviewLayer
    let frontLayer: AVCaptureVideoPreviewLayer
    private let queue = DispatchQueue(label: "dual.session")
    private var configured = false

    override init() {
        backLayer = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
        frontLayer = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
        super.init()
        backLayer.videoGravity = .resizeAspectFill
        frontLayer.videoGravity = .resizeAspectFill
    }

    func start() {
        guard supported else { return }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async { self.message = "אין הרשאה למצלמה" }
                return
            }
            self.queue.async {
                if !self.configured { self.configure() }
                self.session.startRunning()
            }
        }
    }

    func stop() {
        queue.async { self.session.stopRunning() }
    }

    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard let back = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let front = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            DispatchQueue.main.async { self.message = "לא נמצאו שתי מצלמות" }
            return
        }
        for (camera, layer) in [(back, backLayer), (front, frontLayer)] {
            guard let input = try? AVCaptureDeviceInput(device: camera) else { continue }
            session.addInputWithNoConnections(input)
            if let format = camera.formats
                .filter({ $0.isMultiCamSupported })
                .min(by: { abs(width($0) - 1280) < abs(width($1) - 1280) }),
               (try? camera.lockForConfiguration()) != nil {
                camera.activeFormat = format
                camera.unlockForConfiguration()
            }
            if let port = input.ports(for: .video, sourceDeviceType: camera.deviceType,
                                      sourceDevicePosition: camera.position).first {
                let connection = AVCaptureConnection(inputPort: port, videoPreviewLayer: layer)
                if session.canAddConnection(connection) { session.addConnection(connection) }
            }
        }
        configured = true
    }

    private func width(_ format: AVCaptureDevice.Format) -> Int {
        Int(CMVideoFormatDescriptionGetDimensions(format.formatDescription).width)
    }
}

struct DualPreview: UIViewRepresentable {
    let top: AVCaptureVideoPreviewLayer
    let bottom: AVCaptureVideoPreviewLayer

    final class HostView: UIView {
        var top: CALayer?
        var bottom: CALayer?

        override func layoutSubviews() {
            super.layoutSubviews()
            let half = bounds.height / 2
            top?.frame = CGRect(x: 0, y: 0, width: bounds.width, height: half)
            bottom?.frame = CGRect(x: 0, y: half, width: bounds.width, height: half)
        }
    }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.top = top
        view.bottom = bottom
        view.layer.addSublayer(top)
        view.layer.addSublayer(bottom)
        return view
    }

    func updateUIView(_ view: HostView, context: Context) {}
}

struct DualCameraView: View {
    @StateObject private var model = DualCameraModel()

    var body: some View {
        Group {
            if model.supported {
                DualPreview(top: model.backLayer, bottom: model.frontLayer)
                    .ignoresSafeArea(edges: .bottom)
            } else {
                Text("המכשיר לא תומך בשתי מצלמות יחד").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("קדמית ואחורית")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: model.start)
        .onDisappear(perform: model.stop)
        .alert(model.message ?? "", isPresented: Binding(
            get: { model.message != nil },
            set: { if !$0 { model.message = nil } }
        )) {
            Button("אישור", role: .cancel) {}
        }
    }
}
