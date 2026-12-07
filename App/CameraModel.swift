import AVFoundation
import Photos
import SwiftUI

enum Lens: String, CaseIterable, Identifiable {
    case ultraWide = "אולטרה-רחבה"
    case wide = "ראשית"
    case tele = "טלה"

    var id: Self { self }

    var deviceType: AVCaptureDevice.DeviceType {
        switch self {
        case .ultraWide: return .builtInUltraWideCamera
        case .wide: return .builtInWideAngleCamera
        case .tele: return .builtInTelephotoCamera
        }
    }
}

/// Manual controls. Positions are 0...1 and mapped to the active lens range.
struct ManualSettings: Equatable {
    var manualExposure = false
    var iso: Double = 0.2
    var shutter: Double = 0.5
    var manualFocus = false
    var focus: Double = 0.5
    var manualWhiteBalance = false
    var temperature: Double = 5500
}

final class CameraModel: NSObject, ObservableObject {
    @Published var histogram: [CGFloat] = []
    @Published var settings = ManualSettings() { didSet { applySettings() } }
    @Published var lens: Lens = .wide { didSet { switchLens() } }
    @Published var rawEnabled = false
    @Published var shotCount = 0
    @Published var message: String?
    @Published var isoValue = 0
    @Published var shutterText = ""

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "camera.session")
    private let frameQueue = DispatchQueue(label: "camera.frames")
    private var device: AVCaptureDevice?
    private var lastHistogram = Date.distantPast
    private let shotActivity = ShotActivity()

    /// Longest shutter offered; longer values freeze the preview.
    private let maxShutterSeconds = 0.5

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                self.publish { $0.message = "אין הרשאה למצלמה. אפשר לאשר בהגדרות" }
                return
            }
            let lens = self.lens
            self.sessionQueue.async {
                if self.session.inputs.isEmpty { self.configure(lens) }
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { self.session.stopRunning() }
    }

    func capture() {
        let wantsRaw = rawEnabled
        sessionQueue.async {
            guard self.session.isRunning else { return }
            let settings: AVCapturePhotoSettings
            if wantsRaw, let format = self.photoOutput.availableRawPhotoPixelFormatTypes.first {
                settings = AVCapturePhotoSettings(rawPixelFormatType: format)
            } else {
                if wantsRaw { self.publish { $0.message = "RAW לא זמין בעדשה הזו, נשמר רגיל" } }
                settings = AVCapturePhotoSettings()
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    @MainActor
    func endActivity() {
        shotCount = 0
        Task { await shotActivity.end() }
    }

    // MARK: - Session

    private func configure(_ lens: Lens) {
        session.beginConfiguration()
        session.sessionPreset = .photo
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: frameQueue)
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        setInput(lens)
        session.commitConfiguration()
    }

    private func switchLens() {
        let lens = self.lens
        let current = settings
        sessionQueue.async {
            self.session.beginConfiguration()
            self.setInput(lens)
            self.session.commitConfiguration()
            self.apply(current)
        }
    }

    private func setInput(_ lens: Lens) {
        guard let next = AVCaptureDevice.default(lens.deviceType, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: next) else {
            publish { $0.message = "העדשה לא זמינה" }
            return
        }
        session.inputs.forEach(session.removeInput)
        guard session.canAddInput(input) else { return }
        session.addInput(input)
        device = next
        // The app is portrait only; rotate the capture to match.
        if let connection = photoOutput.connection(with: .video),
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }

    // MARK: - Manual controls

    private func applySettings() {
        let current = settings
        sessionQueue.async { self.apply(current) }
    }

    private func apply(_ settings: ManualSettings) {
        guard let device, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }

        if settings.manualExposure, device.isExposureModeSupported(.custom) {
            let format = device.activeFormat
            let iso = format.minISO + Float(settings.iso) * (format.maxISO - format.minISO)
            // Logarithmic scale, so fast shutter speeds get most of the slider.
            let shortest = format.minExposureDuration.seconds
            let longest = min(format.maxExposureDuration.seconds, maxShutterSeconds)
            let seconds = shortest * pow(longest / shortest, settings.shutter)
            device.setExposureModeCustom(
                duration: CMTime(seconds: seconds, preferredTimescale: 1_000_000),
                iso: iso
            )
        } else if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
        }

        if settings.manualFocus, device.isLockingFocusWithCustomLensPositionSupported {
            device.setFocusModeLocked(lensPosition: Float(settings.focus))
        } else if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
        }

        if settings.manualWhiteBalance, device.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            let values = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                temperature: Float(settings.temperature), tint: 0
            )
            var gains = device.deviceWhiteBalanceGains(for: values)
            let limit = device.maxWhiteBalanceGain
            gains.redGain = min(max(gains.redGain, 1), limit)
            gains.greenGain = min(max(gains.greenGain, 1), limit)
            gains.blueGain = min(max(gains.blueGain, 1), limit)
            device.setWhiteBalanceModeLocked(with: gains)
        } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            device.whiteBalanceMode = .continuousAutoWhiteBalance
        }
    }

    private func publish(_ change: @escaping (CameraModel) -> Void) {
        DispatchQueue.main.async { change(self) }
    }
}

// MARK: - Histogram

extension CameraModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard Date().timeIntervalSince(lastHistogram) > 0.1,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastHistogram = Date()

        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return }

        let width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let pixels = base.assumingMemoryBound(to: UInt8.self)

        var bins = [Int](repeating: 0, count: 64)
        for y in stride(from: 0, to: height, by: 8) {
            for x in stride(from: 0, to: width, by: 8) {
                bins[Int(pixels[y * rowBytes + x]) >> 2] += 1
            }
        }
        let peak = CGFloat(max(bins.max() ?? 1, 1))
        let normalized = bins.map { CGFloat($0) / peak }

        let iso = device.map { Int($0.iso) } ?? 0
        let seconds = device?.exposureDuration.seconds ?? 0
        let shutter = seconds <= 0 ? "" :
            seconds < 1 ? "1/\(Int((1 / seconds).rounded()))" : String(format: "%.1fs", seconds)

        publish {
            $0.histogram = normalized
            $0.isoValue = iso
            $0.shutterText = shutter
        }
    }
}

// MARK: - Capture

extension CameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else {
            publish { $0.message = "הצילום נכשל" }
            return
        }
        PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        } completionHandler: { saved, _ in
            Task { @MainActor in
                guard saved else {
                    self.message = "לא נשמר. צריך לאשר גישה לתמונות בהגדרות"
                    return
                }
                self.shotCount += 1
                let state = ShotAttributes.ContentState(
                    count: self.shotCount, iso: self.isoValue, shutter: self.shutterText
                )
                if let problem = await self.shotActivity.report(state) {
                    self.message = problem
                }
            }
        }
    }
}
