import PhotosUI
import SwiftUI
import Vision

struct BackgroundView: View {
    @State private var item: PhotosPickerItem?
    @State private var result: UIImage?
    @State private var busy = false
    @State private var status = "בחר תמונה עם אדם או חפץ"

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                LinearGradient(colors: [.pink, .orange, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let result {
                    Image(uiImage: result).resizable().scaledToFit()
                } else if busy {
                    ProgressView()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .frame(maxHeight: .infinity)

            Text(status).foregroundStyle(.secondary)
            PhotosPicker("בחר תמונה", selection: $item, matching: .images)
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .navigationTitle("הסרת רקע")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task { await process(newItem) }
        }
    }

    private func process(_ newItem: PhotosPickerItem) async {
        busy = true
        result = nil
        status = "מעבד..."
        defer { busy = false }
        guard let data = try? await newItem.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            status = "לא הצלחתי לטעון את התמונה"
            return
        }
        let small = image.normalized(maxSide: 1600)
        let output = await Task.detached { removeBackground(small) }.value
        result = output
        status = output == nil ? "לא נמצא אובייקט בתמונה" : "הרקע הוסר"
    }
}

func removeBackground(_ image: UIImage) -> UIImage? {
    guard let cgImage = image.cgImage else { return nil }
    let request = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(cgImage: cgImage)
    do {
        try handler.perform([request])
        guard let observation = request.results?.first else { return nil }
        let buffer = try observation.generateMaskedImage(
            ofInstances: observation.allInstances,
            from: handler,
            croppedToInstancesExtent: false
        )
        let ciImage = CIImage(cvPixelBuffer: buffer)
        guard let output = CIContext().createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return UIImage(cgImage: output)
    } catch {
        return nil
    }
}

extension UIImage {
    /// Redraws upright (applies EXIF orientation) and caps the longest side.
    func normalized(maxSide: CGFloat) -> UIImage {
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
