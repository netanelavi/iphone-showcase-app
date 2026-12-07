import AVFoundation
import SwiftUI
import Vision

enum VisionMode: String, CaseIterable, Identifiable {
    case text = "טקסט"
    case barcode = "ברקוד"
    case face = "פנים"
    case pose = "תנוחה"
    case hand = "ידיים"
    case classify = "סיווג"
    case animal = "חיות"
    var id: Self { self }
}

struct Detection: Identifiable {
    let id = UUID()
    let rect: CGRect   // normalized, top-left origin
    let label: String
}

final class VisionModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var mode: VisionMode = .text {
        didSet {
            let value = mode
            frameQueue.async { self.currentMode = value }
            boxes = []
            points = []
        }
    }
    @Published var boxes: [Detection] = []
    @Published var points: [CGPoint] = []
    @Published var message: String?

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "vision.session")
    private let frameQueue = DispatchQueue(label: "vision.frames")
    private var currentMode: VisionMode = .text
    private var configured = false
    private var lastRun = Date.distantPast

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async { self.message = "אין הרשאה למצלמה" }
                return
            }
            self.sessionQueue.async {
                if !self.configured { self.configure() }
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { self.session.stopRunning() }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
        }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: frameQueue)
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        configured = true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard Date().timeIntervalSince(lastRun) > 0.1 else { return }
        lastRun = Date()
        let handler = VNImageRequestHandler(cmSampleBuffer: sampleBuffer, orientation: .right)
        var found: [Detection] = []
        var joints: [CGPoint] = []

        switch currentMode {
        case .text:
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            try? handler.perform([request])
            for observation in request.results ?? [] {
                if let text = observation.topCandidates(1).first?.string {
                    found.append(Detection(rect: Self.flip(observation.boundingBox), label: text))
                }
            }
        case .barcode:
            let request = VNDetectBarcodesRequest()
            try? handler.perform([request])
            for observation in request.results ?? [] {
                found.append(Detection(rect: Self.flip(observation.boundingBox),
                                       label: observation.payloadStringValue ?? observation.symbology.rawValue))
            }
        case .face:
            let request = VNDetectFaceRectanglesRequest()
            try? handler.perform([request])
            for observation in request.results ?? [] {
                found.append(Detection(rect: Self.flip(observation.boundingBox), label: ""))
            }
        case .hand:
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 2
            try? handler.perform([request])
            for observation in request.results ?? [] {
                guard let all = try? observation.recognizedPoints(.all) else { continue }
                for (_, point) in all where point.confidence > 0.3 {
                    joints.append(CGPoint(x: point.location.x, y: 1 - point.location.y))
                }
            }
        case .classify:
            let request = VNClassifyImageRequest()
            try? handler.perform([request])
            for observation in (request.results ?? []).filter({ $0.confidence > 0.2 }).prefix(4) {
                found.append(Detection(rect: .zero,
                                       label: "\(observation.identifier) \(Int(observation.confidence * 100))%"))
            }
        case .animal:
            let request = VNRecognizeAnimalsRequest()
            try? handler.perform([request])
            for observation in request.results ?? [] {
                let top = observation.labels.first
                found.append(Detection(rect: Self.flip(observation.boundingBox),
                                       label: "\(top?.identifier ?? "") \(Int((top?.confidence ?? 0) * 100))%"))
            }
        case .pose:
            let request = VNDetectHumanBodyPoseRequest()
            try? handler.perform([request])
            for observation in request.results ?? [] {
                guard let all = try? observation.recognizedPoints(.all) else { continue }
                for (_, point) in all where point.confidence > 0.3 {
                    joints.append(CGPoint(x: point.location.x, y: 1 - point.location.y))
                }
            }
        }

        DispatchQueue.main.async {
            self.boxes = found
            self.points = joints
        }
    }

    /// Vision uses a bottom-left origin; SwiftUI uses top-left.
    private static func flip(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }
}

struct VisionView: View {
    @StateObject private var model = VisionModel()

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                CameraPreview(session: model.session, onShutter: {})
                GeometryReader { geo in
                    ForEach(model.boxes.filter { $0.rect.width > 0 }) { box in
                        Rectangle()
                            .stroke(.yellow, lineWidth: 2)
                            .frame(width: box.rect.width * geo.size.width, height: box.rect.height * geo.size.height)
                            .position(x: box.rect.midX * geo.size.width, y: box.rect.midY * geo.size.height)
                    }
                    ForEach(Array(model.points.enumerated()), id: \.offset) { _, point in
                        Circle()
                            .fill(.green)
                            .frame(width: 10, height: 10)
                            .position(x: point.x * geo.size.width, y: point.y * geo.size.height)
                    }
                }
                .allowsHitTesting(false)
            }
            .aspectRatio(9.0 / 16.0, contentMode: .fit)

            Picker("מצב", selection: $model.mode) {
                ForEach(VisionMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)

            summary
            Spacer(minLength: 0)
        }
        .padding(.horizontal)
        .navigationTitle("זיהוי חי")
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

    @ViewBuilder private var summary: some View {
        switch model.mode {
        case .text, .barcode, .classify, .animal:
            ScrollView {
                Text(model.boxes.map(\.label).joined(separator: "\n"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        case .face:
            Text("פנים: \(model.boxes.count)")
        case .pose, .hand:
            Text("נקודות גוף: \(model.points.count)")
        }
    }
}
