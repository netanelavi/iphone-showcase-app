import Charts
import CoreMotion
import SwiftUI

enum ChartSensor: String, CaseIterable, Identifiable {
    case accelerometer = "תאוצה"
    case gyroscope = "ג׳ירוסקופ"
    case magnetometer = "מגנטומטר"
    var id: Self { self }
}

struct Sample: Identifiable {
    let id: Int
    let x: Double
    let y: Double
    let z: Double
}

final class ChartsModel: ObservableObject {
    @Published var samples: [Sample] = []
    @Published var sensor: ChartSensor = .accelerometer { didSet { restart() } }

    private let motion = CMMotionManager()
    private var counter = 0

    func start() {
        counter = 0
        samples = []
        let handler: (Double, Double, Double) -> Void = { x, y, z in
            self.counter += 1
            self.samples.append(Sample(id: self.counter, x: x, y: y, z: z))
            if self.samples.count > 150 { self.samples.removeFirst(self.samples.count - 150) }
        }
        switch sensor {
        case .accelerometer:
            motion.accelerometerUpdateInterval = 1.0 / 30
            motion.startAccelerometerUpdates(to: .main) { data, _ in
                if let a = data?.acceleration { handler(a.x, a.y, a.z) }
            }
        case .gyroscope:
            motion.gyroUpdateInterval = 1.0 / 30
            motion.startGyroUpdates(to: .main) { data, _ in
                if let r = data?.rotationRate { handler(r.x, r.y, r.z) }
            }
        case .magnetometer:
            motion.magnetometerUpdateInterval = 1.0 / 30
            motion.startMagnetometerUpdates(to: .main) { data, _ in
                if let f = data?.magneticField { handler(f.x, f.y, f.z) }
            }
        }
    }

    func stop() {
        motion.stopAccelerometerUpdates()
        motion.stopGyroUpdates()
        motion.stopMagnetometerUpdates()
    }

    private func restart() {
        stop()
        start()
    }
}

struct ChartsView: View {
    @StateObject private var model = ChartsModel()

    var body: some View {
        VStack(spacing: 12) {
            Picker("חיישן", selection: $model.sensor) {
                ForEach(ChartSensor.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Chart {
                ForEach(model.samples) { sample in
                    LineMark(x: .value("זמן", sample.id), y: .value("ערך", sample.x), series: .value("ציר", "X"))
                        .foregroundStyle(by: .value("ציר", "X"))
                    LineMark(x: .value("זמן", sample.id), y: .value("ערך", sample.y), series: .value("ציר", "Y"))
                        .foregroundStyle(by: .value("ציר", "Y"))
                    LineMark(x: .value("זמן", sample.id), y: .value("ערך", sample.z), series: .value("ציר", "Z"))
                        .foregroundStyle(by: .value("ציר", "Z"))
                }
            }
            .chartXAxis(.hidden)
            .environment(\.layoutDirection, .leftToRight)
            Text("הזז, סובב או קרב מגנט לטלפון").font(.footnote).foregroundStyle(.secondary)
        }
        .padding()
        .navigationTitle("גרפים חיים")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: model.start)
        .onDisappear(perform: model.stop)
    }
}
