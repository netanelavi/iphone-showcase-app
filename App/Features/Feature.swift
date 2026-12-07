import SwiftUI

enum Feature: String, Hashable, Identifiable {
    case camera, video, longExposure, multiLens
    case scan, background
    case ar, room, arFace, depth, objectCapture, photo3D
    case motion, sensors
    case audio
    case haptics
    case connect, uwb
    case security
    case device

    var id: Self { self }

    var title: String {
        switch self {
        case .camera: return "מצלמה מקצועית"
        case .video: return "וידאו: הילוך איטי, ProRes, Log"
        case .longExposure: return "חשיפה ארוכה"
        case .multiLens: return "כל העדשות במקביל"
        case .scan: return "זיהוי חי: טקסט, ברקוד, פנים, תנוחה"
        case .background: return "הסרת רקע"
        case .ar: return "מדידה ואובייקטים (AR)"
        case .room: return "סריקת חדר"
        case .arFace: return "מעקב פנים (TrueDepth)"
        case .depth: return "מפת עומק LiDAR"
        case .objectCapture: return "מודל תלת-ממד של חפץ"
        case .photo3D: return "תמונה תלת-ממדית מעומק"
        case .motion: return "צעדים, מצפן, פלס, תאוצה"
        case .sensors: return "עוד חיישנים: קרבה, אור, AirPods"
        case .audio: return "שמע: תדרים, כיוון, זיהוי, תמלול"
        case .haptics: return "רטט, פנס ומסך 120Hz"
        case .connect: return "GPS, Bluetooth, UWB"
        case .uwb: return "מרחק מדויק בין שני אייפונים"
        case .security: return "Face ID ובריאות"
        case .device: return "מידע על המכשיר"
        }
    }

    var icon: String {
        switch self {
        case .camera: return "camera.aperture"
        case .video: return "video.fill"
        case .longExposure: return "timelapse"
        case .multiLens: return "camera.on.rectangle"
        case .scan: return "text.viewfinder"
        case .background: return "person.crop.circle.badge.minus"
        case .ar: return "ruler"
        case .room: return "cube.transparent"
        case .arFace: return "face.smiling"
        case .depth: return "dot.viewfinder"
        case .objectCapture: return "cube"
        case .photo3D: return "view.3d"
        case .motion: return "figure.walk"
        case .sensors: return "sensor.tag.radiowaves.forward"
        case .audio: return "waveform"
        case .haptics: return "iphone.radiowaves.left.and.right"
        case .connect: return "location.fill"
        case .uwb: return "dot.radiowaves.left.and.right"
        case .security: return "faceid"
        case .device: return "iphone"
        }
    }

    @ViewBuilder var destination: some View {
        switch self {
        case .camera: CameraView()
        case .video: VideoView()
        case .longExposure: LongExposureView()
        case .multiLens: MultiLensView()
        case .scan: VisionView()
        case .background: BackgroundView()
        case .ar: ARDemoView()
        case .room: RoomScanView()
        case .arFace: ARFaceView()
        case .depth: DepthView()
        case .objectCapture: ObjectCaptureScreen()
        case .photo3D: Photo3DView()
        case .motion: MotionView()
        case .sensors: SensorsView()
        case .audio: AudioView()
        case .haptics: HapticsView()
        case .connect: ConnectView()
        case .uwb: UWBView()
        case .security: SecurityView()
        case .device: DeviceInfoView()
        }
    }
}

struct FeatureGroup: Identifiable {
    let title: String
    let items: [Feature]
    var id: String { title }

    static let all: [FeatureGroup] = [
        FeatureGroup(title: "מצלמה", items: [.camera, .video, .longExposure, .multiLens]),
        FeatureGroup(title: "ראייה חכמה", items: [.scan, .background]),
        FeatureGroup(title: "LiDAR ו-AR", items: [.ar, .room, .arFace, .depth, .photo3D, .objectCapture]),
        FeatureGroup(title: "תנועה", items: [.motion, .sensors]),
        FeatureGroup(title: "שמע", items: [.audio]),
        FeatureGroup(title: "מגע ואור", items: [.haptics]),
        FeatureGroup(title: "חיבורים", items: [.connect, .uwb]),
        FeatureGroup(title: "אבטחה ובריאות", items: [.security]),
        FeatureGroup(title: "מערכת", items: [.device]),
    ]
}

/// Lets the Action Button shortcut jump straight to a screen.
final class Router: ObservableObject {
    static let shared = Router()
    @Published var path: [Feature] = []
}

struct StatRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}
