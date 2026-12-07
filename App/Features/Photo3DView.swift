import AVFoundation
import SceneKit
import SwiftUI

/// Takes a photo with depth (from the LiDAR sensor or from the lenses working as a stereo pair)
/// and turns it into a coloured 3D point cloud you can orbit.
final class Photo3DModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var scene: SCNScene?
    @Published var source = ""
    @Published var busy = false
    @Published var message: String?

    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "photo3d.session")
    private var configured = false

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async { self.message = "אין הרשאה למצלמה" }
                return
            }
            self.queue.async {
                if !self.configured { self.configure() }
                if self.configured { self.session.startRunning() }
            }
        }
    }

    func stop() {
        queue.async { self.session.stopRunning() }
    }

    private func configure() {
        let candidates: [(AVCaptureDevice.DeviceType, String)] = [
            (.builtInLiDARDepthCamera, "LiDAR"),
            (.builtInTripleCamera, "שלוש עדשות"),
            (.builtInDualWideCamera, "שתי עדשות"),
            (.builtInDualCamera, "שתי עדשות"),
        ]
        guard let (camera, label) = candidates.lazy.compactMap({ type, label in
            AVCaptureDevice.default(type, for: .video, position: .back).map { ($0, label) }
        }).first, let input = try? AVCaptureDeviceInput(device: camera) else {
            DispatchQueue.main.async { self.message = "אין מצלמה עם עומק" }
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) { session.addOutput(output) }
        output.isDepthDataDeliveryEnabled = output.isDepthDataDeliverySupported
        session.commitConfiguration()
        configured = true
        DispatchQueue.main.async { self.source = label }
    }

    func capture() {
        queue.async {
            guard self.session.isRunning else { return }
            let settings = AVCapturePhotoSettings()
            settings.isDepthDataDeliveryEnabled = self.output.isDepthDataDeliveryEnabled
            DispatchQueue.main.async { self.busy = true }
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let depth = photo.depthData, let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data)?.cgImage else {
            DispatchQueue.main.async {
                self.busy = false
                self.message = "הצילום לא הכיל נתוני עומק"
            }
            return
        }
        let scene = Self.buildScene(depth: depth, image: image)
        DispatchQueue.main.async {
            self.scene = scene
            self.busy = false
        }
    }

    private static func buildScene(depth: AVDepthData, image: CGImage) -> SCNScene? {
        let map = depth.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32).depthDataMap
        let width = CVPixelBufferGetWidth(map)
        let height = CVPixelBufferGetHeight(map)

        // Colours: the photo scaled to the depth map's size.
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &rgba, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        CVPixelBufferLockBaseAddress(map, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(map) else { return nil }
        let rowBytes = CVPixelBufferGetBytesPerRow(map)

        let step = max(1, Int((Double(width * height) / 40000).squareRoot().rounded(.up)))
        let tanHalf = Float(tan(35.0 * Double.pi / 180))   // rough horizontal field of view
        var vertices: [SCNVector3] = []
        var colors: [Float] = []
        for y in stride(from: 0, to: height, by: step) {
            let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: Float32.self)
            for x in stride(from: 0, to: width, by: step) {
                let d = row[x]
                guard d.isFinite, d > 0.1, d < 6 else { continue }
                let u = Float(x) / Float(width) - 0.5
                let v = 0.5 - Float(y) / Float(height)
                vertices.append(SCNVector3(u * 2 * tanHalf * d, v * 2 * tanHalf * d * Float(height) / Float(width), -d))
                let i = (y * width + x) * 4
                colors += [Float(rgba[i]) / 255, Float(rgba[i + 1]) / 255, Float(rgba[i + 2]) / 255, 1]
            }
        }
        guard !vertices.isEmpty else { return nil }

        let indices = (0..<vertices.count).map { UInt32($0) }
        let element = SCNGeometryElement(indices: indices, primitiveType: .point)
        element.pointSize = 4
        element.minimumPointScreenSpaceRadius = 1
        element.maximumPointScreenSpaceRadius = 5
        let colorSource = SCNGeometrySource(data: colors.withUnsafeBufferPointer { Data(buffer: $0) },
                                            semantic: .color, vectorCount: vertices.count,
                                            usesFloatComponents: true, componentsPerVector: 4,
                                            bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), colorSource], elements: [element])
        geometry.firstMaterial?.lightingModel = .constant

        let node = SCNNode(geometry: geometry)
        node.eulerAngles.z = -.pi / 2   // sensor frames are landscape
        let scene = SCNScene()
        scene.background.contents = UIColor.black
        scene.rootNode.addChildNode(node)
        return scene
    }
}

struct Photo3DView: View {
    @StateObject private var model = Photo3DModel()

    var body: some View {
        VStack(spacing: 12) {
            if let scene = model.scene {
                SceneView(scene: scene, options: [.allowsCameraControl])
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Button("צלם שוב") { model.scene = nil }
                Text("גרור כדי לסובב, צבוט כדי להתקרב").font(.footnote).foregroundStyle(.secondary)
            } else {
                CameraPreview(session: model.session, onShutter: model.capture)
                if !model.source.isEmpty {
                    Text("עומק מ: \(model.source)").font(.footnote).foregroundStyle(.secondary)
                }
                Button(action: model.capture) {
                    Circle().fill(.white).frame(width: 68, height: 68)
                }
                .disabled(model.busy)
                .accessibilityLabel("צלם")
            }
        }
        .padding(.horizontal)
        .navigationTitle("תמונה תלת-ממדית")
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
