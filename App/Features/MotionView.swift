import CoreLocation
import CoreMotion
import SwiftUI

final class MotionModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var steps = 0
    @Published var floors = 0
    @Published var distance = 0.0
    @Published var relativeAltitude = 0.0
    @Published var pressure = 0.0
    @Published var altimeterAvailable = true
    @Published var heading = 0.0
    @Published var pitch = 0.0
    @Published var roll = 0.0
    @Published var gravityX = 0.0
    @Published var gravityY = 0.0
    @Published var acceleration = 0.0
    @Published var peak = 0.0
    @Published var rotationRate = 0.0
    @Published var magneticField = 0.0

    private let pedometer = CMPedometer()
    private let altimeter = CMAltimeter()
    private let motion = CMMotionManager()
    private let location = CLLocationManager()

    func start() {
        location.delegate = self
        if CLLocationManager.headingAvailable() { location.startUpdatingHeading() }

        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: Calendar.current.startOfDay(for: Date())) { data, _ in
                guard let data else { return }
                DispatchQueue.main.async {
                    self.steps = data.numberOfSteps.intValue
                    self.floors = data.floorsAscended?.intValue ?? 0
                    self.distance = data.distance?.doubleValue ?? 0
                }
            }
        }

        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: .main) { data, _ in
                guard let data else { return }
                self.relativeAltitude = data.relativeAltitude.doubleValue
                self.pressure = data.pressure.doubleValue
            }
        } else {
            altimeterAvailable = false
        }

        if motion.isMagnetometerAvailable {
            motion.magnetometerUpdateInterval = 0.2
            motion.startMagnetometerUpdates(to: .main) { data, _ in
                guard let f = data?.magneticField else { return }
                self.magneticField = (f.x * f.x + f.y * f.y + f.z * f.z).squareRoot()
            }
        }

        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1.0 / 30.0
            motion.startDeviceMotionUpdates(to: .main) { data, _ in
                guard let data else { return }
                self.pitch = data.attitude.pitch * 180 / .pi
                self.roll = data.attitude.roll * 180 / .pi
                self.gravityX = data.gravity.x
                self.gravityY = data.gravity.y
                let a = data.userAcceleration
                let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
                self.acceleration = magnitude
                let r = data.rotationRate
                self.rotationRate = (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot() * 180 / .pi
                self.peak = max(magnitude, self.peak * 0.97)
            }
        }
    }

    func stop() {
        motion.stopMagnetometerUpdates()
        pedometer.stopUpdates()
        altimeter.stopRelativeAltitudeUpdates()
        motion.stopDeviceMotionUpdates()
        location.stopUpdatingHeading()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        heading = newHeading.magneticHeading
    }
}

struct MotionView: View {
    @StateObject private var model = MotionModel()

    var body: some View {
        List {
            Section("צעדים (מתחילת היום)") {
                StatRow(title: "צעדים", value: "\(model.steps)")
                StatRow(title: "קומות למעלה", value: "\(model.floors)")
                StatRow(title: "מרחק", value: String(format: "%.0f מ׳", model.distance))
            }
            Section("גובה (ברומטר)") {
                if model.altimeterAvailable {
                    StatRow(title: "שינוי גובה", value: String(format: "%.2f מ׳", model.relativeAltitude))
                    StatRow(title: "לחץ", value: String(format: "%.2f kPa", model.pressure))
                } else {
                    Text("לא זמין במכשיר").foregroundStyle(.secondary)
                }
            }
            Section("מצפן") {
                compass
                StatRow(title: "כיוון", value: String(format: "%.0f°", model.heading))
            }
            Section("פלס") {
                level
                StatRow(title: "הטיה קדימה", value: String(format: "%.1f°", model.pitch))
                StatRow(title: "הטיה לצד", value: String(format: "%.1f°", model.roll))
            }
            Section("ג׳ירוסקופ ומגנטומטר") {
                StatRow(title: "מהירות סיבוב", value: String(format: "%.0f°/שנ׳", model.rotationRate))
                StatRow(title: "שדה מגנטי", value: String(format: "%.0f µT", model.magneticField))
            }
            Section("מד תאוצה") {
                ProgressView(value: min(model.acceleration / 3, 1))
                StatRow(title: "עכשיו", value: String(format: "%.2f g", model.acceleration))
                StatRow(title: "שיא", value: String(format: "%.2f g", model.peak))
            }
        }
        .navigationTitle("תנועה")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: model.start)
        .onDisappear(perform: model.stop)
    }

    private var compass: some View {
        ZStack {
            Circle().stroke(.secondary, lineWidth: 2)
            Image(systemName: "location.north.fill")
                .font(.system(size: 60))
                .foregroundStyle(.red)
            Text("N").font(.headline).offset(y: -80)
        }
        .frame(width: 180, height: 180)
        .rotationEffect(.degrees(-model.heading))
        .frame(maxWidth: .infinity)
    }

    private var level: some View {
        ZStack {
            Circle().stroke(.secondary, lineWidth: 2)
            Circle().stroke(.secondary.opacity(0.4), lineWidth: 1).frame(width: 40, height: 40)
            Circle()
                .fill(abs(model.gravityX) < 0.02 && abs(model.gravityY) < 0.02 ? .green : .yellow)
                .frame(width: 28, height: 28)
                .offset(x: model.gravityX * 200, y: -model.gravityY * 200)
        }
        .frame(width: 180, height: 180)
        .frame(maxWidth: .infinity)
    }
}
