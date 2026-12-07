import AVFoundation
import SwiftUI

final class ToneModel: ObservableObject {
    @Published var frequency = 440.0 { didSet { currentFrequency = frequency } }
    @Published var wave = 0 { didSet { currentWave = wave } }
    @Published var playing = false

    private let engine = AVAudioEngine()
    private var currentFrequency = 440.0
    private var currentWave = 0
    private var phase = 0.0

    init() {
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let node = AVAudioSourceNode { [self] _, _, frames, buffers in
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            let step = 2 * Double.pi * currentFrequency / rate
            for frame in 0..<Int(frames) {
                let sample: Float
                switch currentWave {
                case 0: sample = Float(sin(phase))
                case 1: sample = phase < Double.pi ? 1 : -1
                case 2: sample = Float(phase / Double.pi - 1)
                default: sample = Float(abs(phase / Double.pi - 1) * 2 - 1)
                }
                phase += step
                if phase >= 2 * Double.pi { phase -= 2 * Double.pi }
                for buffer in list {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample * 0.25
                }
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
    }

    func toggle() {
        if playing {
            engine.stop()
            playing = false
        } else {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
            playing = (try? engine.start()) != nil
        }
    }

    func stop() {
        engine.stop()
        playing = false
    }
}

struct ToneView: View {
    @StateObject private var model = ToneModel()

    var body: some View {
        VStack(spacing: 20) {
            Text(String(format: "%.0f Hz", model.frequency))
                .font(.system(size: 56, weight: .bold).monospacedDigit())
            Slider(value: $model.frequency, in: 50...2000)
            Picker("צורת גל", selection: $model.wave) {
                Text("סינוס").tag(0)
                Text("ריבועי").tag(1)
                Text("משונן").tag(2)
                Text("משולש").tag(3)
            }
            .pickerStyle(.segmented)
            Button(model.playing ? "עצור" : "נגן") { model.toggle() }
                .buttonStyle(.borderedProminent)
            Text("אפשר לפתוח במקביל את מסך השמע בטלפון שני ולראות את התדר בספקטרום").font(.footnote).foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
        .navigationTitle("מחולל צלילים")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear(perform: model.stop)
    }
}
