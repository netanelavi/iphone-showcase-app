import SwiftUI

enum Feature: String, Hashable, Identifiable {
    case camera, video, longExposure, multiLens, filters
    case scan, background, scanners
    case ar, room, arFace, depth, objectCapture, photo3D
    case motion, sensors, charts, physics
    case audio, tones
    case haptics, draw
    case connect, uwb, map
    case security
    case device
    case translate, language, notifications
    // Need a paid developer account (capabilities a free Apple ID cannot sign).
    case nfc, push, siri, icloud, wallet, weather, wifi

    var id: Self { self }

    var title: String {
        switch self {
        case .camera: return "מצלמה מקצועית"
        case .video: return "וידאו: הילוך איטי, ProRes, Log, קולנועי"
        case .longExposure: return "חשיפה ארוכה"
        case .multiLens: return "כל העדשות במקביל"
        case .filters: return "פילטרים חיים"
        case .scan: return "זיהוי חי: טקסט, ברקוד, פנים, תנוחה"
        case .background: return "הסרת רקע"
        case .scanners: return "סורקי Apple: מסמך וטקסט חי"
        case .ar: return "מדידה ואובייקטים (AR)"
        case .room: return "סריקת חדר"
        case .arFace: return "מעקב פנים (TrueDepth)"
        case .depth: return "מפת עומק LiDAR"
        case .objectCapture: return "מודל תלת-ממד של חפץ"
        case .photo3D: return "תמונה תלת-ממדית מעומק"
        case .motion: return "צעדים, מצפן, פלס, תאוצה"
        case .sensors: return "עוד חיישנים: קרבה, אור, AirPods"
        case .charts: return "גרפים חיים של חיישנים"
        case .physics: return "פיזיקה עם הטיית הטלפון"
        case .audio: return "שמע: תדרים, כיוון, זיהוי, תמלול"
        case .tones: return "מחולל צלילים"
        case .haptics: return "רטט, פנס ומסך 120Hz"
        case .draw: return "ציור"
        case .connect: return "GPS, Bluetooth, UWB"
        case .uwb: return "מרחק מדויק בין שני אייפונים"
        case .map: return "מפה תלת-ממדית"
        case .security: return "Face ID ובריאות"
        case .device: return "מידע על המכשיר"
        case .translate: return "תרגום במכשיר"
        case .language: return "ניתוח טקסט וקוד QR"
        case .notifications: return "התראות מקומיות"
        case .nfc: return "NFC: קריאה וכתיבה"
        case .push: return "התראות Push"
        case .siri: return "Siri וקיצורים"
        case .icloud: return "iCloud ו-CloudKit"
        case .wallet: return "Wallet"
        case .weather: return "מזג אוויר (WeatherKit)"
        case .wifi: return "שם רשת Wi-Fi"
        }
    }

    var icon: String {
        switch self {
        case .camera: return "camera.aperture"
        case .video: return "video.fill"
        case .longExposure: return "timelapse"
        case .multiLens: return "camera.on.rectangle"
        case .filters: return "camera.filters"
        case .scan: return "text.viewfinder"
        case .background: return "person.crop.circle.badge.minus"
        case .scanners: return "doc.viewfinder"
        case .ar: return "ruler"
        case .room: return "cube.transparent"
        case .arFace: return "face.smiling"
        case .depth: return "dot.viewfinder"
        case .objectCapture: return "cube"
        case .photo3D: return "view.3d"
        case .motion: return "figure.walk"
        case .sensors: return "sensor.tag.radiowaves.forward"
        case .charts: return "chart.xyaxis.line"
        case .physics: return "atom"
        case .audio: return "waveform"
        case .tones: return "speaker.wave.3"
        case .haptics: return "iphone.radiowaves.left.and.right"
        case .draw: return "pencil.tip.crop.circle"
        case .connect: return "location.fill"
        case .uwb: return "dot.radiowaves.left.and.right"
        case .map: return "map"
        case .security: return "faceid"
        case .device: return "iphone"
        case .translate: return "translate"
        case .language: return "qrcode"
        case .notifications: return "bell"
        case .nfc: return "wave.3.right.circle"
        case .push: return "bell.badge"
        case .siri: return "mic.circle"
        case .icloud: return "icloud"
        case .wallet: return "wallet.pass"
        case .weather: return "cloud.sun"
        case .wifi: return "wifi"
        }
    }

    @ViewBuilder var destination: some View {
        switch self {
        case .camera: CameraView()
        case .video: VideoView()
        case .longExposure: LongExposureView()
        case .multiLens: MultiLensView()
        case .filters: FiltersView()
        case .scan: VisionView()
        case .background: BackgroundView()
        case .scanners: ScannersView()
        case .ar: ARDemoView()
        case .room: RoomScanView()
        case .arFace: ARFaceView()
        case .depth: DepthView()
        case .objectCapture: ObjectCaptureScreen()
        case .photo3D: Photo3DView()
        case .motion: MotionView()
        case .sensors: SensorsView()
        case .charts: ChartsView()
        case .physics: PhysicsView()
        case .audio: AudioView()
        case .tones: ToneView()
        case .haptics: HapticsView()
        case .draw: DrawView()
        case .connect: ConnectView()
        case .uwb: UWBView()
        case .map: MapDemoView()
        case .security: SecurityView()
        case .device: DeviceInfoView()
        case .translate: TranslateView()
        case .language: LanguageView()
        case .notifications: NotificationsView()
        case .nfc: NFCView()
        case .push: PushView()
        case .siri: SiriView()
        case .icloud: ICloudView()
        case .wallet: WalletView()
        case .weather: WeatherView()
        case .wifi: WifiView()
        }
    }
}

struct FeatureGroup: Identifiable {
    let title: String
    let items: [Feature]
    var id: String { title }

    static var all: [FeatureGroup] {
        var groups = [
            FeatureGroup(title: "מצלמה", items: [.camera, .video, .longExposure, .multiLens, .filters]),
            FeatureGroup(title: "ראייה חכמה", items: [.scan, .background, .scanners]),
            FeatureGroup(title: "LiDAR ו-AR", items: [.ar, .room, .arFace, .depth, .photo3D, .objectCapture]),
            FeatureGroup(title: "תנועה וחיישנים", items: [.motion, .sensors, .charts, .physics]),
            FeatureGroup(title: "שמע", items: [.audio, .tones]),
            FeatureGroup(title: "מגע ואור", items: [.haptics, .draw]),
            FeatureGroup(title: "חיבורים ומיקום", items: [.connect, .uwb, .map]),
            FeatureGroup(title: "אבטחה ובריאות", items: [.security]),
            FeatureGroup(title: "שפה והתראות", items: [.translate, .language, .notifications]),
            FeatureGroup(title: "מערכת", items: [.device]),
        ]
        #if PAID
        groups.append(FeatureGroup(title: "דורש חשבון בתשלום", items: [.nfc, .push, .siri, .icloud, .wallet, .weather, .wifi]))
        #endif
        return groups
    }
}

/// Lets the Action Button shortcut, widgets and Siri jump straight to a screen.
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

struct PaidOnlyView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.fill").font(.largeTitle)
            Text("דורש חשבון מפתחים בתשלום").font(.headline)
            Text("זמין במהדורה Showcase Paid בלבד").foregroundStyle(.secondary)
        }
        .padding()
    }
}
