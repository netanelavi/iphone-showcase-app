import CoreBluetooth
import CoreLocation
import NearbyInteraction
import SwiftUI

final class GPSModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var location: CLLocation?
    @Published var denied = false
    private let manager = CLLocationManager()

    func start() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func stop() { manager.stopUpdatingLocation() }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        location = locations.last
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        denied = manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted
    }
}

final class BLEModel: NSObject, ObservableObject, CBCentralManagerDelegate {
    struct Device: Identifiable {
        let id: UUID
        var name: String
        var rssi: Int
    }

    @Published var devices: [Device] = []
    @Published var state = "מתחבר..."
    private var central: CBCentralManager?

    func start() {
        if let central {
            if central.state == .poweredOn { scan(central) }
        } else {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    func stop() { central?.stopScan() }

    private func scan(_ central: CBCentralManager) {
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            state = "סורק"
            scan(central)
        case .poweredOff: state = "Bluetooth כבוי"
        case .unauthorized: state = "אין הרשאה ל-Bluetooth"
        default: state = "לא זמין"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let rssi = RSSI.intValue
        guard rssi != 127 else { return }
        let name = peripheral.name
            ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
            ?? "ללא שם (\(peripheral.identifier.uuidString.prefix(4)))"
        if let index = devices.firstIndex(where: { $0.id == peripheral.identifier }) {
            if abs(devices[index].rssi - rssi) > 3 { devices[index].rssi = rssi }
        } else if devices.count < 40 {
            devices.append(Device(id: peripheral.identifier, name: name, rssi: rssi))
        }
    }
}

struct ConnectView: View {
    @StateObject private var gps = GPSModel()
    @StateObject private var ble = BLEModel()

    var body: some View {
        List {
            Section("GPS") {
                if gps.denied {
                    Text("אין הרשאת מיקום").foregroundStyle(.secondary)
                } else if let l = gps.location {
                    StatRow(title: "קו רוחב", value: String(format: "%.5f", l.coordinate.latitude))
                    StatRow(title: "קו אורך", value: String(format: "%.5f", l.coordinate.longitude))
                    StatRow(title: "גובה", value: String(format: "%.0f מ׳", l.altitude))
                    StatRow(title: "מהירות", value: String(format: "%.1f קמ״ש", max(l.speed, 0) * 3.6))
                    StatRow(title: "דיוק", value: String(format: "±%.0f מ׳", l.horizontalAccuracy))
                } else {
                    Text("מחפש מיקום...").foregroundStyle(.secondary)
                }
            }
            Section("Bluetooth: \(ble.state)") {
                ForEach(ble.devices.sorted { $0.rssi > $1.rssi }) { device in
                    StatRow(title: device.name, value: "\(device.rssi) dBm")
                }
            }
            Section("UWB (מדידת מרחק מדויקת)") {
                let caps = NISession.deviceCapabilities
                StatRow(title: "מרחק מדויק", value: caps.supportsPreciseDistanceMeasurement ? "נתמך" : "לא נתמך")
                StatRow(title: "כיוון", value: caps.supportsDirectionMeasurement ? "נתמך" : "לא נתמך")
                Text("מדידה בפועל דורשת מכשיר Apple שני עם האפליקציה").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("חיבורים")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            gps.start()
            ble.start()
        }
        .onDisappear {
            gps.stop()
            ble.stop()
        }
    }
}
