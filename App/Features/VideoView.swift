import AVFoundation
import Photos
import SwiftUI

enum VideoMode: String, CaseIterable, Identifiable {
    case standard = "4K 30"
    case slowmo = "איטי 240"
    case prores = "ProRes"
    case log = "ProRes Log"
    case cinematic = "קולנועי"
    var id: Self { self }
}

final class VideoModel: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    @Published var mode: VideoMode = .standard { didSet { applyMode() } }
    @Published var recording = false
    @Published var info = ""
    @Published var message: String?

    let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "video.session")
    private var device: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?
    private var configured = false

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async { self.message = "אין הרשאה למצלמה" }
                return
            }
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                self.queue.async {
                    if !self.configured { self.configure() }
                    self.session.startRunning()
                    self.apply(self.mode)
                }
            }
        }
    }

    func stop() {
        queue.async {
            if self.output.isRecording { self.output.stopRecording() }
            self.session.stopRunning()
        }
    }

    private func configure() {
        session.beginConfiguration()
        if let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) {
            session.addInput(input)
            device = camera
            videoInput = input
        }
        if let mic = AVCaptureDevice.default(for: .audio),
           let input = try? AVCaptureDeviceInput(device: mic), session.canAddInput(input) {
            session.addInput(input)
        }
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        configured = true
    }

    private func applyMode() {
        let value = mode
        queue.async { if self.configured { self.apply(value) } }
    }

    private func apply(_ mode: VideoMode) {
        guard let device else { return }
        let wantsProRes = mode == .prores || mode == .log
        let wantsWidth: Int32 = mode == .slowmo ? 1920 : 3840
        let fps = mode == .slowmo ? 240.0 : 30.0

        if #available(iOS 26.0, *) { videoInput?.isCinematicVideoCaptureEnabled = false }

        let candidates = device.formats.filter { format in
            let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let maxFPS = format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
            if mode == .cinematic {
                if #available(iOS 26.0, *) { return format.isCinematicVideoCaptureSupported && maxFPS >= 30 }
                return false
            }
            guard dims.width == wantsWidth, maxFPS >= fps else { return false }
            if mode == .log && !format.supportedColorSpaces.contains(.appleLog) { return false }
            return true
        }

        var done = false
        session.beginConfiguration()
        for format in candidates {
            do {
                try device.lockForConfiguration()
                device.activeFormat = format
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: Int32(fps))
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: Int32(fps))
                if format.supportedColorSpaces.contains(mode == .log ? .appleLog : .sRGB) {
                    device.activeColorSpace = mode == .log ? .appleLog : .sRGB
                }
                device.unlockForConfiguration()
            } catch { continue }

            if mode == .cinematic, #available(iOS 26.0, *) {
                videoInput?.isCinematicVideoCaptureEnabled = true
            }

            let codec: AVVideoCodecType = wantsProRes ? .proRes422 : .hevc
            if output.availableVideoCodecTypes.contains(codec), let connection = output.connection(with: .video) {
                output.setOutputSettings([AVVideoCodecKey: codec], for: connection)
                let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                let text = "\(dims.width)x\(dims.height) · \(Int(fps)) fps · \(wantsProRes ? "ProRes 422" : "HEVC")"
                    + (mode == .log ? " · Apple Log" : "") + (mode == .cinematic ? " · קולנועי" : "")
                DispatchQueue.main.async { self.info = text }
                done = true
                break
            }
        }
        session.commitConfiguration()
        if !done {
            DispatchQueue.main.async {
                self.info = "המצב לא נתמך במכשיר"
            }
        }
    }

    func toggleRecording() {
        queue.async {
            if self.output.isRecording {
                self.output.stopRecording()
            } else {
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
                self.output.startRecording(to: url, recordingDelegate: self)
                DispatchQueue.main.async { self.recording = true }
            }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        DispatchQueue.main.async { self.recording = false }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self.message = "אין הרשאה לשמירה בגלריה" }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputFileURL)
            }) { ok, _ in
                try? FileManager.default.removeItem(at: outputFileURL)
                DispatchQueue.main.async { self.message = ok ? "הוידאו נשמר בגלריה" : "השמירה נכשלה" }
            }
        }
    }
}

struct VideoView: View {
    @StateObject private var model = VideoModel()

    var body: some View {
        VStack(spacing: 12) {
            CameraPreview(session: model.session, onShutter: model.toggleRecording)
            Picker("מצב", selection: $model.mode) {
                ForEach(VideoMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(model.recording)
            Text(model.info).font(.footnote).foregroundStyle(.secondary)
            Button(action: model.toggleRecording) {
                Circle()
                    .fill(.red)
                    .frame(width: 68, height: 68)
                    .overlay(Circle().stroke(.white, lineWidth: 4))
                    .overlay { if model.recording { RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 24, height: 24) } }
            }
            .accessibilityLabel(model.recording ? "עצור הקלטה" : "התחל הקלטה")
        }
        .padding(.horizontal)
        .navigationTitle("וידאו")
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
