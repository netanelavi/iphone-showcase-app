import CoreImage.CIFilterBuiltins
import NaturalLanguage
import SwiftUI

struct LanguageView: View {
    @State private var text = "Tim Cook visited Paris and loved the food. It was a wonderful trip!"

    var body: some View {
        List {
            Section("טקסט") {
                TextField("כתוב משהו", text: $text, axis: .vertical)
            }
            Section("ניתוח במכשיר") {
                StatRow(title: "שפה", value: language)
                StatRow(title: "רגש", value: sentiment)
                StatRow(title: "מילים", value: "\(wordCount)")
                StatRow(title: "שמות ומקומות", value: entities.isEmpty ? "—" : entities.joined(separator: ", "))
            }
            Section("קוד QR") {
                if let image = qrImage {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 220)
                        .padding(8)
                        .background(.white)
                }
            }
        }
        .navigationTitle("טקסט חכם")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var language: String {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let dominant = recognizer.dominantLanguage else { return "—" }
        return Locale(identifier: "he").localizedString(forLanguageCode: dominant.rawValue) ?? dominant.rawValue
    }

    private var sentiment: String {
        let tagger = NLTagger(tagSchemes: [.sentimentScore])
        tagger.string = text
        let (tag, _) = tagger.tag(at: text.startIndex, unit: .paragraph, scheme: .sentimentScore)
        let score = Double(tag?.rawValue ?? "0") ?? 0
        let label = score > 0.2 ? "חיובי" : score < -0.2 ? "שלילי" : "ניטרלי"
        return "\(label) (\(String(format: "%.1f", score)))"
    }

    private var wordCount: Int {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).count
    }

    private var entities: [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var found: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            if let tag, [NLTag.personalName, .placeName, .organizationName].contains(tag) {
                found.append(String(text[range]))
            }
            return true
        }
        return found
    }

    private var qrImage: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
