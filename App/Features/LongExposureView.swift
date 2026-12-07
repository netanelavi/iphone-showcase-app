import AVFoundation
import CoreImage
import Photos
import SwiftUI

enum LongExposureMode: String, CaseIterable, Identifiable {
    case trails = "שובלי אור"
    case smooth = "החלקה"
    var id: Self { self }
}

/// Combines video frames into one still: "lighten" keeps light trails, averaging smooths motion.
final class LongExposureModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var mode: LongExposureMode = .trails
    @Published var seconds = 5
    @Published var front = false { didSet { switchCamera() } }
    @Published var progress = 0.0
    @Published var capturing = false
    @Published var result: UIImage?
    @Published var message: String?

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "longexp.session")
    private let frameQueue = DispatchQueue(label: "longexp.frames")
    private let context = CIContext()
    private var configured = false
    private var device: AVCaptureDevice?

    // Touched only on frameQueue.
    private var active = false
    private var accumulated: CIImage?
    private var frames = 0
    private var startTime: CMTime?
    private var activeMode: LongExposureMode = .trails
    private var activeSeconds = 5.0
    private var isFront = false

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
        setInput(front: false)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: frameQueue)
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        configured = true
    }

    private func setInput(front: Bool) {
        for input in session.inputs { session.removeInput(input) }
        let position: AVCaptureDevice.Position = front ? .front : .back
        if let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
           let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) {
            session.addInput(input)
            device = camera
        }
    }

    private func switchCamera() {
        let useFront = front
        sessionQueue.async {
            guard self.configured else { return }
            self.session.beginConfiguration()
            self.setInput(front: useFront)
            self.session.commitConfiguration()
        }
        frameQueue.async { self.isFront = useFront }
    }

    func begin() {
        let selectedMode = mode
        let duration = Double(seconds)
        result = nil
        progress = 0
        capturing = true
        sessionQueue.async {
            if let device = self.device, (try? device.lockForConfiguration()) != nil {
                if device.isExposureModeSupported(.locked) { device.exposureMode = .locked }
                device.unlockForConfiguration()
            }
        }
        frameQueue.async {
            self.activeMode = selectedMode
            self.activeSeconds = duration
            self.accumulated = nil
            self.frames = 0
            self.startTime = nil
            self.active = true
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard active, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        if startTime == nil { startTime = time }
        let elapsed = CMTimeGetSeconds(time - (startTime ?? time))

        let frame = CIImage(cvPixelBuffer: buffer)
        var next = frame
        if let previous = accumulated {
            switch activeMode {
            case .trails:
                next = frame.applyingFilter("CILightenBlendMode", parameters: [kCIInputBackgroundImageKey: previous])
            case .smooth:
                let weight = CGFloat(1) / CGFloat(frames + 1)
                let newPart = Self.scaled(frame, weight)
                let oldPart = Self.scaled(previous, 1 - weight)
                next = newPart.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: oldPart])
            }
        }
        // Flatten each step so the camera's pixel buffers are released.
        if let cg = context.createCGImage(next, from: frame.extent, format: .RGBA16,
                                          colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) {
            accumulated = CIImage(cgImage: cg)
        }
        frames += 1

        let fraction = min(elapsed / activeSeconds, 1)
        DispatchQueue.main.async { self.progress = fraction }

        if elapsed >= activeSeconds {
            active = false
            finish()
        }
    }

    private static func scaled(_ image: CIImage, _ factor: CGFloat) -> CIImage {
        image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: factor, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: factor, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: factor, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
    }

    private func finish() {
        sessionQueue.async {
            if let device = self.device, (try? device.lockForConfiguration()) != nil {
                device.exposureMode = .continuousAutoExposure
                device.unlockForConfiguration()
            }
        }
        guard let image = accumulated,
              let cg = context.createCGImage(image, from: image.extent) else {
            DispatchQueue.main.async {
                self.capturing = false
                self.message = "הצילום נכשל"
            }
            return
        }
        // Sensor frames are landscape; the phone is held in portrait.
        let picture = UIImage(cgImage: cg, scale: 1, orientation: isFront ? .leftMirrored : .right)
        DispatchQueue.main.async {
            self.result = picture
            self.capturing = false
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: picture)
            }) { ok, _ in
                if ok { DispatchQueue.main.async { self.message = "נשמר בגלריה" } }
            }
        }
    }
}

struct LongExposureView: View {
    @StateObject private var model = LongExposureModel()

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                CameraPreview(session: model.session, onShutter: {})
                if let result = model.result {
                    Image(uiImage: result).resizable().scaledToFit().background(.black)
                }
            }
            if model.capturing { ProgressView(value: model.progress) }
            Picker("מצב", selection: $model.mode) {
                ForEach(LongExposureMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(model.mode == .trails
                 ? "שובלי אור: נשמר הפיקסל הבהיר ביותר מכל הפריימים. אורות נעים (מכוניות, כוכבים, זיקוקים) משאירים קו."
                 : "החלקה: ממוצע של כל הפריימים. מים נעשים משיי, אנשים נעים נמרחים או נעלמים, והבהירות נשארת רגילה.")
                .font(.footnote).foregroundStyle(.secondary)
            Toggle("מצלמה קדמית (סלפי)", isOn: $model.front).disabled(model.capturing)
            Picker("משך", selection: $model.seconds) {
                Text("3 שנ׳").tag(3)
                Text("5 שנ׳").tag(5)
                Text("10 שנ׳").tag(10)
            }
            .pickerStyle(.segmented)
            Button(action: model.begin) {
                Circle().fill(.white).frame(width: 68, height: 68)
            }
            .disabled(model.capturing)
            .accessibilityLabel("צלם")
            Text("מומלץ לייצב את הטלפון על משטח").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .navigationTitle("חשיפה ארוכה")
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
