import AVFoundation
import SwiftUI

/// One live preview per lens, all running at once, each with its own zoom.
final class LensTile: ObservableObject, Identifiable {
    let id = UUID()
    let name: String
    let device: AVCaptureDevice
    let layer: AVCaptureVideoPreviewLayer
    let maxZoom: Double
    private let queue: DispatchQueue

    @Published var zoom = 1.0 {
        didSet {
            let value = zoom
            queue.async {
                guard (try? self.device.lockForConfiguration()) != nil else { return }
                self.device.videoZoomFactor = CGFloat(value)
                self.device.unlockForConfiguration()
            }
        }
    }

    init(name: String, device: AVCaptureDevice, layer: AVCaptureVideoPreviewLayer, queue: DispatchQueue) {
        self.name = name
        self.device = device
        self.layer = layer
        self.queue = queue
        self.maxZoom = Double(min(device.maxAvailableVideoZoomFactor, 10))
    }
}

final class MultiLensModel: NSObject, ObservableObject {
    @Published var tiles: [LensTile] = []
    @Published var message: String?
    let supported = AVCaptureMultiCamSession.isMultiCamSupported

    private let session = AVCaptureMultiCamSession()
    private let queue = DispatchQueue(label: "multilens.session")
    private var configured = false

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

    private func name(for device: AVCaptureDevice) -> String {
        if device.position == .front { return "קדמית" }
        switch device.deviceType {
        case .builtInUltraWideCamera: return "אולטרה-רחבה"
        case .builtInTelephotoCamera: return "טלה"
        default: return "ראשית"
        }
    }

    private func configure() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera],
            mediaType: .video, position: .unspecified)
        // Largest set of cameras the hardware can run together.
        guard let set = discovery.supportedMultiCamDeviceSets.max(by: { $0.count < $1.count }) else {
            DispatchQueue.main.async { self.message = "אין שילוב נתמך של מצלמות" }
            return
        }
        let order: [AVCaptureDevice.DeviceType] = [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera]
        let devices = set.sorted {
            let a = order.firstIndex(of: $0.deviceType) ?? 0, b = order.firstIndex(of: $1.deviceType) ?? 0
            return $0.position == $1.position ? a < b : $0.position == .back
        }

        var built: [LensTile] = []
        session.beginConfiguration()
        for camera in devices {
            guard let input = try? AVCaptureDeviceInput(device: camera) else { continue }
            session.addInputWithNoConnections(input)
            if let format = camera.formats.filter({ $0.isMultiCamSupported })
                .min(by: { width($0) < width($1) }),
               (try? camera.lockForConfiguration()) != nil {
                camera.activeFormat = format
                camera.unlockForConfiguration()
            }
            let layer = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
            layer.videoGravity = .resizeAspectFill
            guard let port = input.ports(for: .video, sourceDeviceType: camera.deviceType,
                                         sourceDevicePosition: camera.position).first else { continue }
            let connection = AVCaptureConnection(inputPort: port, videoPreviewLayer: layer)
            guard session.canAddConnection(connection) else { continue }
            session.addConnection(connection)
            if session.hardwareCost > 1 || session.systemPressureCost > 1 {
                // Too much for the hardware: drop this camera again.
                session.removeConnection(connection)
                session.removeInput(input)
                continue
            }
            built.append(LensTile(name: name(for: camera), device: camera, layer: layer, queue: queue))
        }
        session.commitConfiguration()
        configured = true
        DispatchQueue.main.async { self.tiles = built }
    }

    private func width(_ format: AVCaptureDevice.Format) -> Int {
        Int(CMVideoFormatDescriptionGetDimensions(format.formatDescription).width)
    }
}

struct LayerView: UIViewRepresentable {
    let layer: CALayer

    final class Host: UIView {
        var child: CALayer?
        override func layoutSubviews() {
            super.layoutSubviews()
            child?.frame = bounds
        }
    }

    func makeUIView(context: Context) -> Host {
        let view = Host()
        view.child = layer
        view.layer.addSublayer(layer)
        view.clipsToBounds = true
        return view
    }

    func updateUIView(_ view: Host, context: Context) {}
}

struct LensTileView: View {
    @ObservedObject var tile: LensTile

    var body: some View {
        VStack(spacing: 4) {
            LayerView(layer: tile.layer)
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    Text("\(tile.name) \(String(format: "%.1f", tile.zoom))×")
                        .font(.caption.bold())
                        .padding(4)
                        .background(.black.opacity(0.5), in: Capsule())
                        .padding(6)
                }
            Slider(value: $tile.zoom, in: 1...max(tile.maxZoom, 1.01))
        }
    }
}

struct MultiLensView: View {
    @StateObject private var model = MultiLensModel()

    var body: some View {
        ScrollView {
            if !model.supported {
                Text("המכשיר לא תומך בכמה מצלמות יחד").foregroundStyle(.secondary).padding()
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(model.tiles) { LensTileView(tile: $0) }
                }
                .padding()
            }
        }
        .navigationTitle("כל העדשות")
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
