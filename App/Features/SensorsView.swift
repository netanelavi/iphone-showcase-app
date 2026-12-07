import AVFoundation
import CoreMotion
import Network
import SwiftUI

final class SensorsModel: NSObject, ObservableObject, CMHeadphoneMotionManagerDelegate {
    @Published var near = false
    @Published var orientation = "—"
    @Published var activity = "—"
    @Published var activityAvailable = true
    @Published var airPodsConnected = false
    @Published var airPodsAvailable = true
    @Published var headPitch = 0.0
    @Published var headYaw = 0.0
    @Published var headRoll = 0.0
    @Published var ev = 0.0
    @Published var lux = 0.0
    @Published var iso = 0.0
    @Published var network = "—"

    private let activityManager = CMMotionActivityManager()
    private let headphones = CMHeadphoneMotionManager()
    private let monitor = NWPathMonitor()
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "sensors.session")
    private var camera: AVCaptureDevice?
    private var timer: Timer?

    func start() {
        let device = UIDevice.current
        device.isProximityMonitoringEnabled = true
        device.beginGeneratingDeviceOrientationNotifications()
        near = device.proximityState
        orientation = Self.name(device.orientation)
        NotificationCenter.default.addObserver(self, selector: #selector(proximityChanged),
                                               name: UIDevice.proximityStateDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(orientationChanged),
                                               name: UIDevice.orientationDidChangeNotification, object: nil)

        if CMMotionActivityManager.isActivityAvailable() {
            activityManager.startActivityUpdates(to: .main) { activity in
                guard let activity else { return }
                self.activity = Self.name(activity)
            }
        } else {
            activityAvailable = false
        }

        headphones.delegate = self
        if headphones.isDeviceMotionAvailable {
            headphones.startDeviceMotionUpdates(to: .main) { data, _ in
                guard let data else { return }
                self.headPitch = data.attitude.pitch * 180 / .pi
                self.headYaw = data.attitude.yaw * 180 / .pi
                self.headRoll = data.attitude.roll * 180 / .pi
            }
        } else {
            airPodsAvailable = false
        }

        monitor.pathUpdateHandler = { path in
            var kind = "אין חיבור"
            if path.status == .satisfied {
                if path.usesInterfaceType(.wifi) { kind = "Wi-Fi" }
                else if path.usesInterfaceType(.cellular) { kind = "סלולרי" }
                else if path.usesInterfaceType(.wiredEthernet) { kind = "כבל" }
                else { kind = "מחובר" }
                if path.isExpensive { kind += " (יקר)" }
                if path.isConstrained { kind += " (חיסכון נתונים)" }
            }
            DispatchQueue.main.async { self.network = kind }
        }
        monitor.start(queue: queue)

        startLightMeter()
    }

    func stop() {
        let device = UIDevice.current
        device.isProximityMonitoringEnabled = false
        device.endGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.removeObserver(self)
        activityManager.stopActivityUpdates()
        headphones.stopDeviceMotionUpdates()
        monitor.cancel()
        timer?.invalidate()
        queue.async { self.session.stopRunning() }
    }

    @objc private func proximityChanged() { near = UIDevice.current.proximityState }
    @objc private func orientationChanged() { orientation = Self.name(UIDevice.current.orientation) }

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) { airPodsConnected = true }
    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) { airPodsConnected = false }

    /// The phone has no public ambient light API, so read the camera's own auto exposure.
    private func startLightMeter() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else { return }
            self.queue.async {
                if self.session.inputs.isEmpty,
                   let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                   let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input) {
                    self.session.addInput(input)
                    self.camera = device
                }
                self.session.startRunning()
            }
            DispatchQueue.main.async {
                self.timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in self.readLight() }
            }
        }
    }

    private func readLight() {
        guard let camera else { return }
        let seconds = CMTimeGetSeconds(camera.exposureDuration)
        let aperture = Double(camera.lensAperture)
        let sensitivity = Double(camera.iso)
        guard seconds > 0, aperture > 0, sensitivity > 0 else { return }
        let ev100 = log2(aperture * aperture / seconds) - log2(sensitivity / 100)
        ev = ev100
        iso = sensitivity
        lux = 2.5 * pow(2, ev100)
    }

    private static func name(_ orientation: UIDeviceOrientation) -> String {
        switch orientation {
        case .portrait: return "זקוף"
        case .portraitUpsideDown: return "הפוך"
        case .landscapeLeft: return "על הצד שמאלה"
        case .landscapeRight: return "על הצד ימינה"
        case .faceUp: return "מסך למעלה"
        case .faceDown: return "מסך למטה"
        default: return "לא ידוע"
        }
    }

    private static func name(_ activity: CMMotionActivity) -> String {
        var parts: [String] = []
        if activity.stationary { parts.append("עומד") }
        if activity.walking { parts.append("הולך") }
        if activity.running { parts.append("רץ") }
        if activity.cycling { parts.append("על אופניים") }
        if activity.automotive { parts.append("ברכב") }
        return parts.isEmpty ? "לא ידוע" : parts.joined(separator: ", ")
    }
}

struct SensorsView: View {
    @StateObject private var model = SensorsModel()

    var body: some View {
        List {
            Section("חיישן קרבה") {
                StatRow(title: "משהו קרוב למסך", value: model.near ? "כן" : "לא")
                Text("קרב יד לחלק העליון של המסך. המסך יכבה כשמשהו קרוב").font(.footnote).foregroundStyle(.secondary)
            }
            Section("אור סביב (מד אור מהמצלמה)") {
                StatRow(title: "EV", value: String(format: "%.1f", model.ev))
                StatRow(title: "בערך", value: String(format: "%.0f לוקס", model.lux))
                StatRow(title: "ISO", value: String(format: "%.0f", model.iso))
                Text("הערכה לפי החשיפה האוטומטית של המצלמה, לא חיישן ייעודי").font(.footnote).foregroundStyle(.secondary)
            }
            Section("כיוון המכשיר") {
                StatRow(title: "מצב", value: model.orientation)
            }
            Section("פעילות") {
                if model.activityAvailable {
                    StatRow(title: "מזוהה", value: model.activity)
                } else {
                    Text("לא זמין").foregroundStyle(.secondary)
                }
            }
            Section("חיישני תנועה של AirPods") {
                if model.airPodsAvailable {
                    StatRow(title: "מחוברות", value: model.airPodsConnected ? "כן" : "לא")
                    StatRow(title: "הטיית ראש קדימה", value: String(format: "%.0f°", model.headPitch))
                    StatRow(title: "סיבוב ראש", value: String(format: "%.0f°", model.headYaw))
                    StatRow(title: "הטיית ראש לצד", value: String(format: "%.0f°", model.headRoll))
                } else {
                    Text("לא זמין").foregroundStyle(.secondary)
                }
            }
            Section("רשת") {
                StatRow(title: "חיבור", value: model.network)
            }
        }
        .navigationTitle("עוד חיישנים")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: model.start)
        .onDisappear(perform: model.stop)
    }
}
