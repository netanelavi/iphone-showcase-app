import SwiftUI

// Screens for capabilities a free Apple ID cannot sign. They only exist in the "Showcase Paid" target
// (compilation condition PAID); the free build shows a lock screen instead.

#if PAID

import CloudKit
import CoreLocation
import CoreNFC
import Intents
import NetworkExtension
import PassKit
import UniformTypeIdentifiers
import WeatherKit

// MARK: - NFC

final class NFCModel: NSObject, ObservableObject, NFCNDEFReaderSessionDelegate {
    @Published var result = "הצמד תג NFC לחלק העליון של הטלפון"
    private var session: NFCNDEFReaderSession?
    private var textToWrite: String?

    func scan(write text: String? = nil) {
        guard NFCNDEFReaderSession.readingAvailable else {
            result = "NFC לא זמין במכשיר"
            return
        }
        textToWrite = text
        let session = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        session.alertMessage = text == nil ? "הצמד תג לקריאה" : "הצמד תג לכתיבה"
        session.begin()
        self.session = session
    }

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        let code = (error as? NFCReaderError)?.code
        if code == .readerSessionInvalidationErrorUserCanceled { return }
        DispatchQueue.main.async { self.result = error.localizedDescription }
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {}

    func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else { return }
        let text = textToWrite
        session.connect(to: tag) { error in
            if let error {
                session.invalidate(errorMessage: error.localizedDescription)
                return
            }
            tag.queryNDEFStatus { status, _, _ in
                if let text {
                    let payload: NFCNDEFPayload? = NFCNDEFPayload.wellKnownTypeTextPayload(string: text, locale: Locale(identifier: "he"))
                    guard status == .readWrite, let payload else {
                        session.invalidate(errorMessage: "התג לא ניתן לכתיבה")
                        return
                    }
                    tag.writeNDEF(NFCNDEFMessage(records: [payload])) { error in
                        DispatchQueue.main.async { self.result = error == nil ? "נכתב: \(text)" : "הכתיבה נכשלה" }
                        session.invalidate()
                    }
                } else {
                    tag.readNDEF { message, _ in
                        let lines = (message?.records ?? []).map { record -> String in
                            if let text = record.wellKnownTypeTextPayload().0 { return text }
                            if let url = record.wellKnownTypeURIPayload() { return url.absoluteString }
                            return "(\(record.payload.count) בתים)"
                        }
                        DispatchQueue.main.async { self.result = lines.isEmpty ? "תג ריק" : lines.joined(separator: "\n") }
                        session.invalidate()
                    }
                }
            }
        }
    }
}

struct NFCView: View {
    @StateObject private var model = NFCModel()
    @State private var text = "שלום מהאייפון"

    var body: some View {
        List {
            Section("קריאה") {
                Button("קרא תג") { model.scan() }
                Text(model.result)
            }
            Section("כתיבה") {
                TextField("טקסט", text: $text)
                Button("כתוב לתג") { model.scan(write: text) }
            }
        }
        .navigationTitle("NFC")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Push

final class PushState: ObservableObject {
    static let shared = PushState()
    @Published var token = ""
    @Published var error = ""
}

final class PushAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        DispatchQueue.main.async { PushState.shared.token = deviceToken.map { String(format: "%02x", $0) }.joined() }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        DispatchQueue.main.async { PushState.shared.error = error.localizedDescription }
    }
}

struct PushView: View {
    @ObservedObject private var state = PushState.shared

    var body: some View {
        List {
            Section {
                Button("בקש הרשאה ורשום ל-Push") {
                    Task {
                        let granted = try? await UNUserNotificationCenter.current()
                            .requestAuthorization(options: [.alert, .sound, .badge])
                        if granted == true { UIApplication.shared.registerForRemoteNotifications() }
                    }
                }
            }
            if !state.token.isEmpty {
                Section("Device token") {
                    Text(state.token).font(.footnote.monospaced()).textSelection(.enabled)
                    Button("העתק") { UIPasteboard.general.string = state.token }
                }
            }
            if !state.error.isEmpty {
                Section("שגיאה") { Text(state.error) }
            }
            Section {
                Text("שולחים התראה לטוקן הזה דרך APNs (למשל עם כלי שורת פקודה ומפתח .p8). Bundle ID: app.showcase.paid")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Push")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Siri

struct SiriView: View {
    @State private var status = "לא נבדק"

    var body: some View {
        List {
            Section("הרשאה") {
                StatRow(title: "Siri", value: status)
                Button("בקש הרשאה") {
                    INPreferences.requestSiriAuthorization { _ in
                        DispatchQueue.main.async { status = Self.name(INPreferences.siriAuthorizationStatus()) }
                    }
                }
            }
            Section {
                Text("הפעולה \"פתח מצלמה מקצועית\" נתרמה ל-Siri. אפשר להוסיף אותה בקיצורים, ולהגיד \"מצלמה מקצועית\"")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Siri")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { status = Self.name(INPreferences.siriAuthorizationStatus()) }
        .userActivity("app.showcase.openCamera") { activity in
            activity.title = "פתח מצלמה מקצועית"
            activity.isEligibleForSearch = true
            activity.isEligibleForPrediction = true
            activity.suggestedInvocationPhrase = "מצלמה מקצועית"
        }
    }

    private static func name(_ status: INSiriAuthorizationStatus) -> String {
        switch status {
        case .authorized: return "מאושר"
        case .denied: return "נדחה"
        case .restricted: return "מוגבל"
        default: return "לא נבדק"
        }
    }
}

// MARK: - iCloud

struct ICloudView: View {
    @State private var counter = Int(NSUbiquitousKeyValueStore.default.longLong(forKey: "counter"))
    @State private var account = "—"
    @State private var note = ""
    @State private var notes: [String] = []
    @State private var message = ""

    private var database: CKDatabase { CKContainer(identifier: "iCloud.app.showcase.paid").privateCloudDatabase }

    var body: some View {
        List {
            Section("חשבון") {
                StatRow(title: "iCloud", value: account)
            }
            Section("Key-value (מסתנכרן בין מכשירים)") {
                Stepper("מונה: \(counter)", value: $counter)
                    .onChange(of: counter) { _, value in
                        NSUbiquitousKeyValueStore.default.set(Int64(value), forKey: "counter")
                        NSUbiquitousKeyValueStore.default.synchronize()
                    }
            }
            Section("CloudKit") {
                TextField("הערה", text: $note)
                Button("שמור בענן") { Task { await save() } }
                Button("טען הערות") { Task { await load() } }
                ForEach(notes, id: \.self) { Text($0) }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("iCloud")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            switch try? await CKContainer(identifier: "iCloud.app.showcase.paid").accountStatus() {
            case .available: account = "מחובר"
            case .noAccount: account = "לא מחובר"
            default: account = "לא זמין"
            }
        }
    }

    private func save() async {
        let record = CKRecord(recordType: "Note")
        record["text"] = note
        do {
            _ = try await database.save(record)
            message = "נשמר"
            note = ""
        } catch {
            message = error.localizedDescription
        }
    }

    private func load() async {
        do {
            let query = CKQuery(recordType: "Note", predicate: NSPredicate(value: true))
            let (matches, _) = try await database.records(matching: query, resultsLimit: 10)
            notes = matches.compactMap { _, result in (try? result.get())?["text"] as? String }
            message = "נטענו \(notes.count)"
        } catch {
            message = error.localizedDescription
        }
    }
}

// MARK: - Wallet

struct AddPassController: UIViewControllerRepresentable {
    let pass: PKPass

    func makeUIViewController(context: Context) -> UIViewController {
        let controller: PKAddPassesViewController? = PKAddPassesViewController(pass: pass)
        return controller ?? UIViewController()
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

struct WalletView: View {
    @State private var passes: [PKPass] = []
    @State private var importing = false
    @State private var newPass: PKPass?
    @State private var message = ""

    var body: some View {
        List {
            Section("זמינות") {
                StatRow(title: "ספריית כרטיסים", value: PKPassLibrary.isPassLibraryAvailable() ? "זמינה" : "לא זמינה")
                StatRow(title: "Apple Pay", value: PKPaymentAuthorizationController.canMakePayments() ? "זמין" : "לא זמין")
            }
            Section("כרטיסים של האפליקציה (\(passes.count))") {
                ForEach(passes, id: \.serialNumber) { Text($0.localizedName) }
            }
            Section("הוספת כרטיס") {
                Button("בחר קובץ .pkpass") { importing = true }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                Text("כרטיס Wallet חייב להיות חתום בתעודת Pass Type ID שלך. הקובץ נוצר מחוץ לאפליקציה")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Wallet")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { passes = PKPassLibrary().passes() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType("com.apple.pkpass") ?? .data]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                newPass = try PKPass(data: Data(contentsOf: url))
                message = ""
            } catch {
                message = "הקובץ לא כרטיס תקין"
            }
        }
        .sheet(item: Binding(get: { newPass.map(IdentifiedPass.init) }, set: { if $0 == nil { newPass = nil } })) {
            AddPassController(pass: $0.pass)
        }
    }

    private struct IdentifiedPass: Identifiable {
        let pass: PKPass
        var id: String { pass.passTypeIdentifier + pass.serialNumber }
    }
}

// MARK: - WeatherKit

struct WeatherView: View {
    @StateObject private var gps = GPSModel()
    @State private var lines: [(String, String)] = []
    @State private var message = "מחפש מיקום..."

    var body: some View {
        List {
            if lines.isEmpty {
                Text(message).foregroundStyle(.secondary)
            }
            ForEach(lines, id: \.0) { StatRow(title: $0.0, value: $0.1) }
        }
        .navigationTitle("מזג אוויר")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: gps.start)
        .onDisappear(perform: gps.stop)
        .onChange(of: gps.location) { _, location in
            guard let location, lines.isEmpty else { return }
            Task { await load(location) }
        }
    }

    private func load(_ location: CLLocation) async {
        do {
            let weather = try await WeatherService.shared.weather(for: location)
            let now = weather.currentWeather
            lines = [
                ("מצב", now.condition.description),
                ("טמפרטורה", now.temperature.formatted()),
                ("מורגשת", now.apparentTemperature.formatted()),
                ("לחות", "\(Int(now.humidity * 100))%"),
                ("רוח", now.wind.speed.formatted()),
                ("UV", "\(now.uvIndex.value)"),
                ("לחץ", now.pressure.formatted()),
            ]
        } catch {
            message = error.localizedDescription
        }
    }
}

// MARK: - Wi-Fi

struct WifiView: View {
    @StateObject private var gps = GPSModel()
    @State private var ssid = "—"
    @State private var bssid = "—"

    var body: some View {
        List {
            StatRow(title: "שם הרשת", value: ssid)
            StatRow(title: "BSSID", value: bssid)
            Text("דורש הרשאת מיקום, ורק כשמחוברים ל-Wi-Fi").font(.footnote).foregroundStyle(.secondary)
        }
        .navigationTitle("Wi-Fi")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            gps.start()
            NEHotspotNetwork.fetchCurrent { network in
                DispatchQueue.main.async {
                    ssid = network?.ssid ?? "לא זמין"
                    bssid = network?.bssid ?? "—"
                }
            }
        }
        .onDisappear(perform: gps.stop)
    }
}

#else

struct NFCView: View { var body: some View { PaidOnlyView() } }
struct PushView: View { var body: some View { PaidOnlyView() } }
struct SiriView: View { var body: some View { PaidOnlyView() } }
struct ICloudView: View { var body: some View { PaidOnlyView() } }
struct WalletView: View { var body: some View { PaidOnlyView() } }
struct WeatherView: View { var body: some View { PaidOnlyView() } }
struct WifiView: View { var body: some View { PaidOnlyView() } }

#endif
