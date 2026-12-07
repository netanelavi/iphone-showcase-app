import SwiftUI
import VisionKit

struct DocumentScanner: UIViewControllerRepresentable {
    let onFinish: ([UIImage]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onFinish: ([UIImage]) -> Void
        init(onFinish: @escaping ([UIImage]) -> Void) { self.onFinish = onFinish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            onFinish((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onFinish([]) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFinish([])
        }
    }
}

struct LiveScanner: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.text(), .barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: true,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        DispatchQueue.main.async { try? scanner.startScanning() }
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: ()) {
        scanner.stopScanning()
    }
}

struct ScannersView: View {
    @State private var showDocument = false
    @State private var pages: [UIImage] = []
    @State private var live = false

    var body: some View {
        VStack(spacing: 12) {
            if live {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    LiveScanner().clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Text("הסורק החי לא זמין (הרשאה או מכשיר)").foregroundStyle(.secondary)
                }
            } else {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(Array(pages.enumerated()), id: \.offset) { _, page in
                            Image(uiImage: page).resizable().scaledToFit().frame(height: 300)
                        }
                    }
                }
                if pages.isEmpty { Text("לא נסרק מסמך").foregroundStyle(.secondary) }
            }
            Picker("מצב", selection: $live) {
                Text("מסמך").tag(false)
                Text("טקסט וברקוד חי").tag(true)
            }
            .pickerStyle(.segmented)
            if !live {
                Button("סרוק מסמך") { showDocument = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(!VNDocumentCameraViewController.isSupported)
                Text("הסורק מזהה שוליים, מיישר ומשפר את הדף").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding()
        .navigationTitle("סורקי Apple")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showDocument) {
            DocumentScanner { images in
                pages = images
                showDocument = false
            }
            .ignoresSafeArea()
        }
    }
}
