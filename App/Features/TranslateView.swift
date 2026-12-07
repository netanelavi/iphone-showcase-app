import SwiftUI
import Translation

struct TranslateView: View {
    @State private var input = "Hello, how are you today?"
    @State private var output = ""
    @State private var target = "es"
    @State private var configuration: TranslationSession.Configuration?

    private let languages = [("es", "ספרדית"), ("fr", "צרפתית"), ("de", "גרמנית"), ("ru", "רוסית"),
                             ("ar", "ערבית"), ("en", "אנגלית"), ("ja", "יפנית")]

    var body: some View {
        VStack(spacing: 12) {
            TextField("טקסט לתרגום", text: $input, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Picker("לשפה", selection: $target) {
                ForEach(languages, id: \.0) { Text($0.1).tag($0.0) }
            }
            Button("תרגם") {
                let next = TranslationSession.Configuration(source: nil, target: Locale.Language(identifier: target))
                if configuration == next { configuration?.invalidate() } else { configuration = next }
            }
            .buttonStyle(.borderedProminent)
            Text(output).font(.title3).frame(maxWidth: .infinity, alignment: .leading)
            Text("התרגום רץ במכשיר. בפעם הראשונה iOS מציע להוריד את השפה. לא כל שפה נתמכת, ועברית תלויה בגרסת iOS")
                .font(.footnote).foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
        .navigationTitle("תרגום")
        .navigationBarTitleDisplayMode(.inline)
        .translationTask(configuration) { session in
            do {
                let response = try await session.translate(input)
                output = response.targetText
            } catch {
                output = "שגיאה: \(error.localizedDescription)"
            }
        }
    }
}
