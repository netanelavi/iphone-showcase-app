import Accelerate
import AVFoundation
import SoundAnalysis
import Speech
import SwiftUI

enum AudioTab: String, CaseIterable, Identifiable {
    case meter = "עוצמה"
    case tuner = "כיוון"
    case sounds = "זיהוי"
    case speech = "תמלול"
    case speak = "הקראה"
    var id: Self { self }
}

final class AudioModel: NSObject, ObservableObject, SNResultsObserving {
    @Published var tab: AudioTab = .meter { didSet { tabChanged() } }
    @Published var db = -90.0
    @Published var spectrum: [Float] = Array(repeating: 0, count: 48)
    @Published var frequency = 0.0
    @Published var noteName = "—"
    @Published var cents = 0
    @Published var sounds: [String] = []
    @Published var transcript = ""
    @Published var message: String?

    private let engine = AVAudioEngine()
    private var analyzer: SNAudioStreamAnalyzer?
    private let analysisQueue = DispatchQueue(label: "audio.analysis")
    private var speechRequest: SFSpeechAudioBufferRecognitionRequest?
    private var speechTask: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "he-IL"))
    private var running = false
    private let synthesizer = AVSpeechSynthesizer()
    private let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    func start() {
        AVAudioApplication.requestRecordPermission { granted in
            DispatchQueue.main.async {
                if granted {
                    self.begin()
                } else {
                    self.message = "אין הרשאה למיקרופון"
                }
            }
        }
    }

    private func begin() {
        guard !running else { return }
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try audioSession.setActive(true)
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            analyzer = SNAudioStreamAnalyzer(format: format)
            input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, time in
                self?.process(buffer, time)
            }
            engine.prepare()
            try engine.start()
            running = true
            tabChanged()
        } catch {
            message = "לא הצלחתי להפעיל את המיקרופון"
        }
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        stopSpeech()
        analyzer?.removeAllRequests()
        analyzer = nil
        running = false
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    // MARK: - Analysis (runs on the audio thread)

    private func process(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) {
        let n = Int(buffer.frameLength)
        guard n > 0, let samples = buffer.floatChannelData?[0] else { return }
        let rate = buffer.format.sampleRate

        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(n))
        let level = Double(20 * log10(max(rms, 1e-7)))

        let bands = spectrumBands(samples, n, rate)
        let pitch = detectPitch(samples, n, rate, rms: rms)

        if tab == .sounds, let analyzer {
            analysisQueue.async { analyzer.analyze(buffer, atAudioFramePosition: time.sampleTime) }
        }
        speechRequest?.append(buffer)

        var note = "—"
        var offset = 0
        if pitch > 0 {
            let midi = 69 + 12 * log2(pitch / 440)
            let rounded = midi.rounded()
            offset = Int(((midi - rounded) * 100).rounded())
            let index = Int(rounded)
            note = noteNames[((index % 12) + 12) % 12] + "\(index / 12 - 1)"
        }

        DispatchQueue.main.async {
            self.db = level
            self.spectrum = bands
            self.frequency = pitch
            self.noteName = note
            self.cents = offset
        }
    }

    private func goertzel(_ x: UnsafePointer<Float>, _ n: Int, _ freq: Double, _ rate: Double) -> Float {
        let k = 2 * cos(2 * Double.pi * freq / rate)
        var s1 = 0.0
        var s2 = 0.0
        for i in 0..<n {
            let s = Double(x[i]) + k * s1 - s2
            s2 = s1
            s1 = s
        }
        let power = s1 * s1 + s2 * s2 - k * s1 * s2
        return Float(max(power, 0).squareRoot() / Double(n))
    }

    /// 48 log-spaced bands from 60 Hz to 12 kHz, scaled to 0...1.
    private func spectrumBands(_ x: UnsafePointer<Float>, _ n: Int, _ rate: Double) -> [Float] {
        let count = 48
        let length = min(n, 2048)
        return (0..<count).map { i in
            let freq = 60 * pow(12000.0 / 60.0, Double(i) / Double(count - 1))
            guard freq < rate / 2 else { return 0 }
            let magnitude = goertzel(x, length, freq, rate)
            let db = 20 * log10(max(magnitude, 1e-7))
            return min(max((db + 90) / 70, 0), 1)
        }
    }

    /// Autocorrelation pitch detection, 60 Hz to 1.2 kHz.
    private func detectPitch(_ x: UnsafePointer<Float>, _ n: Int, _ rate: Double, rms: Float) -> Double {
        guard rms > 0.01 else { return 0 }
        let window = min(n / 2, 2048)
        let minLag = Int(rate / 1200)
        let maxLag = Int(rate / 60)
        guard n - window >= maxLag, maxLag > minLag + 2 else { return 0 }

        var energy: Float = 0
        vDSP_dotpr(x, 1, x, 1, &energy, vDSP_Length(window))
        guard energy > 0 else { return 0 }

        var corr = [Float](repeating: 0, count: maxLag + 2)
        var best: Float = 0
        for lag in minLag...maxLag {
            var c: Float = 0
            vDSP_dotpr(x, 1, x + lag, 1, &c, vDSP_Length(window))
            corr[lag] = c / energy
            best = max(best, corr[lag])
        }
        guard best > 0.5 else { return 0 }

        for lag in (minLag + 1)..<maxLag {
            if corr[lag] >= best * 0.9, corr[lag] >= corr[lag - 1], corr[lag] >= corr[lag + 1] {
                let a = corr[lag - 1], b = corr[lag], c = corr[lag + 1]
                let denominator = a - 2 * b + c
                let shift = denominator != 0 ? 0.5 * (a - c) / denominator : 0
                return rate / (Double(lag) + Double(shift))
            }
        }
        return 0
    }

    func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "he-IL")
        synthesizer.speak(utterance)
    }

    // MARK: - Tabs

    private func tabChanged() {
        guard running else { return }
        analyzer?.removeAllRequests()
        if tab == .sounds, let analyzer,
           let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) {
            try? analyzer.add(request, withObserver: self)
        }
        if tab != .speak { synthesizer.stopSpeaking(at: .immediate) }
        if tab == .speech { startSpeech() } else { stopSpeech() }
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        let top = result.classifications
            .filter { $0.confidence > 0.3 }
            .prefix(4)
            .map { "\($0.identifier.replacingOccurrences(of: "_", with: " ")) \(Int($0.confidence * 100))%" }
        DispatchQueue.main.async { self.sounds = Array(top) }
    }

    private func startSpeech() {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized, let recognizer = self.recognizer, recognizer.isAvailable else {
                    self.message = "תמלול לא זמין (הרשאה או שפה)"
                    return
                }
                guard self.tab == .speech, self.speechRequest == nil else { return }
                let request = SFSpeechAudioBufferRecognitionRequest()
                request.shouldReportPartialResults = true
                self.speechRequest = request
                self.transcript = ""
                self.speechTask = recognizer.recognitionTask(with: request) { result, error in
                    DispatchQueue.main.async {
                        if let result { self.transcript = result.bestTranscription.formattedString }
                        if error != nil || result?.isFinal == true { self.stopSpeech() }
                    }
                }
            }
        }
    }

    private func stopSpeech() {
        speechRequest?.endAudio()
        speechTask?.cancel()
        speechRequest = nil
        speechTask = nil
    }
}

struct AudioView: View {
    @StateObject private var model = AudioModel()
    @State private var speakText = "שלום, זו הדגמה של הקראה"

    var body: some View {
        VStack(spacing: 16) {
            Picker("מצב", selection: $model.tab) {
                ForEach(AudioTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            switch model.tab {
            case .meter: meter
            case .tuner: tuner
            case .sounds: sounds
            case .speech: speech
            case .speak: speak
            }
            Spacer(minLength: 0)
        }
        .padding()
        .navigationTitle("שמע")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: model.start)
        .onDisappear(perform: model.stop)
        .alert(model.message ?? "", isPresented: Binding(
            get: { model.message != nil },
            set: { if !$0 { model.message = nil } }
        )) {
            Button("אישור", role: .cancel) {}
        }
    }

    private var spectrumBars: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(model.spectrum.enumerated()), id: \.offset) { _, value in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(.cyan)
                        .frame(height: max(2, geo.size.height * CGFloat(value)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: 160)
    }

    private var meter: some View {
        VStack(spacing: 12) {
            Text(String(format: "%.0f dB", model.db))
                .font(.system(size: 56, weight: .bold).monospacedDigit())
            Text("יחסי למקסימום של המיקרופון, לא מכויל").font(.caption).foregroundStyle(.secondary)
            ProgressView(value: min(max((model.db + 90) / 90, 0), 1))
            Text("ספקטרום (60Hz עד 12kHz)").font(.footnote).foregroundStyle(.secondary)
            spectrumBars
        }
    }

    private var tuner: some View {
        VStack(spacing: 12) {
            Text(model.noteName).font(.system(size: 80, weight: .bold))
            Text(model.frequency > 0 ? String(format: "%.1f Hz", model.frequency) : "נגן צליל אחד")
                .foregroundStyle(.secondary)
            ZStack {
                Capsule().fill(.secondary.opacity(0.3)).frame(height: 8)
                Rectangle().fill(.secondary).frame(width: 2, height: 24)
                Circle()
                    .fill(abs(model.cents) <= 5 && model.frequency > 0 ? .green : .orange)
                    .frame(width: 24, height: 24)
                    .offset(x: CGFloat(max(-50, min(50, model.cents))) * 2.5)
            }
            .environment(\.layoutDirection, .leftToRight)
            Text("\(model.cents) סנט")
        }
    }

    private var sounds: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.sounds.isEmpty {
                Text("מקשיב...").foregroundStyle(.secondary)
            }
            ForEach(model.sounds, id: \.self) { Text($0).font(.title3) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var speech: some View {
        ScrollView {
            Text(model.transcript.isEmpty ? "דבר בעברית..." : model.transcript)
                .font(.title3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var speak: some View {
        VStack(spacing: 12) {
            TextField("טקסט להקראה", text: $speakText, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Button("הקרא") { model.speak(speakText) }
                .buttonStyle(.borderedProminent)
        }
    }
}
