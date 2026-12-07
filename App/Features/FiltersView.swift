import AVFoundation
import CoreImage
import SwiftUI

enum FilterKind: String, CaseIterable, Identifiable {
    case noir = "שחור-לבן"
    case sepia = "סיפיה"
    case comic = "קומיקס"
    case pixel = "פיקסלים"
    case bloom = "זוהר"
    case invert = "היפוך"
    case thermal = "תרמי"
    case xray = "רנטגן"
    var id: Self { self }

    func apply(to image: CIImage) -> CIImage {
        switch self {
        case .noir: return image.applyingFilter("CIPhotoEffectNoir")
        case .sepia: return image.applyingFilter("CISepiaTone", parameters: ["inputIntensity": 1])
        case .comic: return image.applyingFilter("CIComicEffect")
        case .pixel: return image.applyingFilter("CIPixellate", parameters: ["inputScale": 14])
        case .bloom: return image.applyingFilter("CIBloom", parameters: ["inputIntensity": 1.5, "inputRadius": 12])
        case .invert: return image.applyingFilter("CIColorInvert")
        case .thermal: return image.applyingFilter("CIThermal")
        case .xray: return image.applyingFilter("CIXRay")
        }
    }
}

final class FiltersModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var image: UIImage?
    @Published var kind: FilterKind = .noir { didSet { let value = kind; frameQueue.async { self.active = value } } }
    @Published var message: String?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "filters.session")
    private let frameQueue = DispatchQueue(label: "filters.frames")
    private let context = CIContext()
    private var configured = false
    private var active: FilterKind = .noir
    private var last = Date.distantPast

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
        if let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) {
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
        guard Date().timeIntervalSince(last) > 0.04, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        last = Date()
        let source = CIImage(cvPixelBuffer: buffer)
        let filtered = active.apply(to: source)
        guard let cg = context.createCGImage(filtered, from: source.extent) else { return }
        let picture = UIImage(cgImage: cg, scale: 1, orientation: .right)
        DispatchQueue.main.async { self.image = picture }
    }
}

struct FiltersView: View {
    @StateObject private var model = FiltersModel()

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Color.black
                if let image = model.image { Image(uiImage: image).resizable().scaledToFit() }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Picker("פילטר", selection: $model.kind) {
                ForEach(FilterKind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 100)
        }
        .padding()
        .navigationTitle("פילטרים חיים")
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
