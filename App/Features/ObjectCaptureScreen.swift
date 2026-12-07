import QuickLook
import RealityKit
import SwiftUI

struct ObjectCaptureScreen: View {
    @State private var session: ObjectCaptureSession?
    @State private var status = "מוכן"
    @State private var progress = 0.0
    @State private var working = false
    @State private var model: URL?
    @State private var preview: URL?

    var body: some View {
        Group {
            if !ObjectCaptureSession.isSupported {
                Text("המכשיר לא תומך בסריקת חפצים").foregroundStyle(.secondary)
            } else {
                VStack(spacing: 12) {
                    if let session {
                        ObjectCaptureView(session: session)
                        controls(for: session)
                    } else if working {
                        ProgressView(value: progress)
                    } else {
                        Spacer()
                        Button("התחל סריקה") { begin() }.buttonStyle(.borderedProminent)
                        Spacer()
                    }
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                    if let model {
                        HStack {
                            Button("צפה במודל") { preview = model }
                            ShareLink(item: model)
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("מודל תלת-ממד")
        .navigationBarTitleDisplayMode(.inline)
        .quickLookPreview($preview)
    }

    @ViewBuilder private func controls(for session: ObjectCaptureSession) -> some View {
        switch session.state {
        case .ready:
            Button("זהה חפץ במרכז") { session.startDetecting() }.buttonStyle(.borderedProminent)
        case .detecting:
            Button("התחל צילום") { session.startCapturing() }.buttonStyle(.borderedProminent)
        case .capturing:
            Button("סיום") { session.finish() }.buttonStyle(.borderedProminent)
        default:
            ProgressView()
        }
    }

    private func begin() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let images = root.appendingPathComponent("Images")
        let output = root.appendingPathComponent("model.usdz")
        do {
            try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        } catch {
            status = "לא הצלחתי ליצור תיקייה"
            return
        }
        let newSession = ObjectCaptureSession()
        newSession.start(imagesDirectory: images, configuration: ObjectCaptureSession.Configuration())
        session = newSession
        model = nil
        status = "כוון את המצלמה לחפץ על משטח"

        Task {
            for await state in newSession.stateUpdates {
                if case .completed = state {
                    session = nil
                    await reconstruct(images: images, output: output)
                    return
                }
                if case .failed = state {
                    session = nil
                    status = "הסריקה נכשלה"
                    return
                }
            }
        }
    }

    private func reconstruct(images: URL, output: URL) async {
        working = true
        progress = 0
        status = "בונה מודל, זה לוקח כמה דקות"
        defer { working = false }
        do {
            let reconstruction = try PhotogrammetrySession(input: images, configuration: PhotogrammetrySession.Configuration())
            try reconstruction.process(requests: [.modelFile(url: output, detail: .reduced)])
            for try await result in reconstruction.outputs {
                switch result {
                case .requestProgress(_, let fraction):
                    progress = fraction
                case .requestComplete:
                    model = output
                    status = "המודל מוכן"
                case .requestError(_, let error):
                    status = "שגיאה: \(error.localizedDescription)"
                default:
                    break
                }
            }
        } catch {
            status = "שגיאה: \(error.localizedDescription)"
        }
    }
}
