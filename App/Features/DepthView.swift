import AVFoundation
import SwiftUI

/// Live LiDAR depth map: near is bright, far is dark.
final class DepthModel: NSObject, ObservableObject, AVCaptureDepthDataOutputDelegate {
    @Published var image: UIImage?
    @Published var center = "—"
    @Published var message: String?

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "depth.session")
    private var configured = false
    private var lastFrame = Date.distantPast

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
        guard let device = AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else {
            DispatchQueue.main.async { self.message = "אין חיישן LiDAR" }
            return
        }
        session.beginConfiguration()
        if session.canAddInput(input) { session.addInput(input) }
        let output = AVCaptureDepthDataOutput()
        output.isFilteringEnabled = true
        output.setDelegate(self, callbackQueue: queue)
        if session.canAddOutput(output) { session.addOutput(output) }

        if let format = device.formats.first(where: { !$0.supportedDepthDataFormats.isEmpty }),
           (try? device.lockForConfiguration()) != nil {
            device.activeFormat = format
            let depthFormats = format.supportedDepthDataFormats
            device.activeDepthDataFormat = depthFormats.first {
                CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_DepthFloat32
            } ?? depthFormats.first
            device.unlockForConfiguration()
        }
        session.commitConfiguration()
        configured = true
    }

    func depthDataOutput(_ output: AVCaptureDepthDataOutput, didOutput depthData: AVDepthData,
                         timestamp: CMTime, connection: AVCaptureConnection) {
        guard Date().timeIntervalSince(lastFrame) > 0.06 else { return }
        lastFrame = Date()
        let map = depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32).depthDataMap
        CVPixelBufferLockBaseAddress(map, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(map) else { return }
        let width = CVPixelBufferGetWidth(map)
        let height = CVPixelBufferGetHeight(map)
        let rowBytes = CVPixelBufferGetBytesPerRow(map)

        var pixels = [UInt8](repeating: 0, count: width * height)
        var middle: Float = 0
        for y in 0..<height {
            let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: Float32.self)
            for x in 0..<width {
                let d = row[x]
                if x == width / 2 && y == height / 2 { middle = d }
                if d.isFinite && d > 0 {
                    pixels[y * width + x] = UInt8((1 - min(max((d - 0.2) / 3.8, 0), 1)) * 255)
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                               bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                               bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider, decode: nil,
                               shouldInterpolate: false, intent: .defaultIntent) else { return }
        let picture = UIImage(cgImage: cg, scale: 1, orientation: .right)
        let text = middle.isFinite && middle > 0 ? String(format: "%.2f מ׳", middle) : "—"
        DispatchQueue.main.async {
            self.image = picture
            self.center = text
        }
    }
}

struct DepthView: View {
    @StateObject private var model = DepthModel()

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Color.black
                if let image = model.image {
                    Image(uiImage: image).resizable().scaledToFit()
                    Circle().stroke(.red, lineWidth: 2).frame(width: 16, height: 16)
                }
            }
            Text("מרחק במרכז: \(model.center)").font(.title3.monospacedDigit())
            Text("בהיר = קרוב, כהה = רחוק").font(.footnote).foregroundStyle(.secondary)
        }
        .padding()
        .navigationTitle("מפת עומק")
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
