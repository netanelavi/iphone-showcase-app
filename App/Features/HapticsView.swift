import AVFoundation
import CoreHaptics
import SwiftUI

enum HapticPattern: String, CaseIterable, Identifiable {
    case tap = "הקשה"
    case heartbeat = "דופק"
    case ramp = "גל עולה"
    case rain = "גשם"
    case buzz = "זמזום"
    var id: Self { self }
}

final class HapticsModel: ObservableObject {
    let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?

    init() {
        guard supported else { return }
        engine = try? CHHapticEngine()
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
    }

    private func transient(_ time: Double, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private func continuous(_ time: Double, _ duration: Double, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time, duration: duration)
    }

    func play(_ pattern: HapticPattern) {
        guard let engine else { return }
        var events: [CHHapticEvent] = []
        var curves: [CHHapticParameterCurve] = []

        switch pattern {
        case .tap:
            events = [transient(0, 1, 0.8)]
        case .heartbeat:
            for beat in 0..<4 {
                let t = Double(beat) * 0.9
                events.append(transient(t, 1, 0.3))
                events.append(transient(t + 0.18, 0.6, 0.2))
            }
        case .ramp:
            events = [continuous(0, 2, 1, 0.5)]
            curves = [CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
                .init(relativeTime: 0, value: 0.05),
                .init(relativeTime: 2, value: 1),
            ], relativeTime: 0)]
        case .rain:
            for _ in 0..<40 {
                events.append(transient(Double.random(in: 0...3), Float.random(in: 0.2...0.7), Float.random(in: 0.3...1)))
            }
        case .buzz:
            events = [continuous(0, 1, 1, 1)]
        }

        do {
            let hapticPattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: hapticPattern)
            try engine.start()
            try player.start(atTime: 0)
        } catch {}
    }
}

/// Counts real display refreshes to show ProMotion working.
final class FrameMeter: NSObject, ObservableObject {
    @Published var fps = 0
    @Published var phase = 0.0
    var target = 120 { didSet { applyRange() } }

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var smooth = 0.0

    func start() {
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        self.link = link
        applyRange()
        link.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    private func applyRange() {
        let value = Float(target)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: value, maximum: value, preferred: value)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = link.timestamp - last
        last = link.timestamp
        guard dt > 0, dt < 0.5 else { return }
        smooth = smooth * 0.9 + (1 / dt) * 0.1
        phase = (phase + dt / 2).truncatingRemainder(dividingBy: 1)
        fps = Int(smooth.rounded())
    }
}

struct HapticsView: View {
    @StateObject private var haptics = HapticsModel()
    @StateObject private var meter = FrameMeter()
    @State private var torch = 0.0
    @State private var rate = 120

    var body: some View {
        List {
            Section("רטט") {
                if haptics.supported {
                    ForEach(HapticPattern.allCases) { pattern in
                        Button(pattern.rawValue) { haptics.play(pattern) }
                    }
                } else {
                    Text("המכשיר לא תומך ברטט מתקדם").foregroundStyle(.secondary)
                }
            }
            Section("פנס") {
                Slider(value: $torch, in: 0...1)
                    .onChange(of: torch) { _, value in setTorch(Float(value)) }
                Text(torch == 0 ? "כבוי" : "עוצמה \(Int(torch * 100))%").foregroundStyle(.secondary)
            }
            Section("מסך") {
                Picker("קצב רענון", selection: $rate) {
                    Text("24").tag(24)
                    Text("60").tag(60)
                    Text("120").tag(120)
                }
                .pickerStyle(.segmented)
                .onChange(of: rate) { _, value in meter.target = value }
                StatRow(title: "נמדד", value: "\(meter.fps) fps")
                GeometryReader { geo in
                    Circle()
                        .fill(.cyan)
                        .frame(width: 30, height: 30)
                        .offset(x: (geo.size.width - 30) * CGFloat(0.5 - 0.5 * cos(meter.phase * 2 * .pi)))
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(height: 30)
            }
        }
        .navigationTitle("מגע ואור")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { meter.start() }
        .onDisappear {
            meter.stop()
            setTorch(0)
        }
    }

    private func setTorch(_ level: Float) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if level <= 0 {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: min(level, AVCaptureDevice.maxAvailableTorchLevel))
            }
            device.unlockForConfiguration()
        } catch {}
    }
}
