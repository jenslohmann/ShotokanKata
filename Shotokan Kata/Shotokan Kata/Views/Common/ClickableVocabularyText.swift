import SwiftUI

struct ClickableVocabularyText: View {
    let text: String
    let vocabularyTerms: [VocabularyTerm]
    let enableTapGesture: Bool
    let onBackgroundTap: (() -> Void)?
    let lineLimit: Int?
    let highlightColor: Color?
    let baseColor: Color?

    @State private var presentedTerm: VocabularyTerm?

    init(text: String, vocabularyTerms: [VocabularyTerm], enableTapGesture: Bool = true, onBackgroundTap: (() -> Void)? = nil, lineLimit: Int? = nil, highlightColor: Color? = nil, baseColor: Color? = nil) {
        self.text = text
        self.vocabularyTerms = vocabularyTerms
        self.enableTapGesture = enableTapGesture
        self.onBackgroundTap = onBackgroundTap
        self.lineLimit = lineLimit
        self.highlightColor = highlightColor
        self.baseColor = baseColor
    }

    var body: some View {
        if vocabularyTerms.isEmpty {
            // Simple text without vocabulary highlighting
            Text(text)
                .textSelection(.enabled)
                .contentShape(Rectangle())
                .lineLimit(lineLimit)
                .onTapGesture {
                    onBackgroundTap?()
                }
        } else {
            // Text with vocabulary highlighting and clickable links
            Text(buildAttributedStringWithLinks())
                .textSelection(.enabled)
                .lineLimit(lineLimit)
                .contentShape(Rectangle())
                .environment(\.openURL, OpenURLAction { url in
                    // Intercept our custom vocabulary URLs before they reach the system
                    if url.scheme == "vocabulary" {
                        handleVocabularyTermURL(url)
                        return .handled
                    }
                    return .systemAction
                })
                .onTapGesture {
                    // Handle background taps (for expansion) when not clicking on a link
                    onBackgroundTap?()
                }
                .sheet(item: $presentedTerm) { term in
                    NavigationStack {
                        VocabularyDetailView(term: term)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button(NSLocalizedString("common.done", comment: "Done")) {
                                        presentedTerm = nil
                                    }
                                }
                            }
                    }
                    .presentationDetents([.medium, .large])
                }
        }
    }

    private func buildAttributedStringWithLinks() -> AttributedString {
        var attributedString = AttributedString(text)

        // Apply base color to all text first, if specified
        if let baseColor = baseColor {
            attributedString.foregroundColor = baseColor
        }

        // Only add links if tap gestures are enabled
        guard enableTapGesture else {
            return attributedString
        }

        let characters = attributedString.characters
        for match in VocabularyMatcher.matches(in: text, terms: vocabularyTerms) {
            let lower = characters.index(characters.startIndex, offsetBy: match.range.lowerBound)
            let upper = characters.index(lower, offsetBy: match.range.count)
            let range = lower..<upper

            // Style the vocabulary term
            attributedString[range].foregroundColor = highlightColor ?? .japaneseRed
            attributedString[range].font = .body.weight(.bold)

            // Add clickable link using custom URL scheme
            if let url = URL(string: "vocabulary://\(match.termId)") {
                attributedString[range].link = url
            }
        }

        return attributedString
    }

    private func handleVocabularyTermURL(_ url: URL) {
        // Parse the vocabulary term ID from the URL
        guard url.scheme == "vocabulary",
              let termIdString = url.host,
              let termId = Int(termIdString) else {
            return
        }

        // Find the vocabulary term by ID
        guard let term = vocabularyTerms.first(where: { $0.id == termId }) else {
            return
        }

        presentedTerm = term
    }
}

// MARK: - Vocabulary Matching

/// Finds vocabulary terms in a text.
///
/// - Matching ignores case and diacritics, so "kosa-dachi" finds "Kōsa-dachi".
/// - Only whole words match, and a hyphen counts as part of a word, so "Uke" is not found inside
///   "age-uke". The hyphens in the kata data therefore decide how words group: "Hidari ashi-dachi"
///   links Hidari + Ashi-dachi, while "Hidari-ashi zenkutsu" links Hidari-ashi + Zenkutsu.
/// - Exact spellings are matched first. A second, tolerant pass then treats hyphens and spaces as the
///   same, so "empi uchi" still finds "Empi-uchi" and "Hiza-age-ate" finds "Hiza age-ate".
/// - Longer terms are matched before shorter ones, text that is already linked is never linked again,
///   and each term is linked at most once (its first occurrence).
struct VocabularyMatcher {
    struct Match: Equatable {
        let termId: Int
        /// Range in `Character` offsets of the text.
        let range: Range<Int>
    }

    static func matches(in text: String, terms: [VocabularyTerm]) -> [Match] {
        let characters = Array(text)
        guard !characters.isEmpty else { return [] }

        // Longest terms first, so a compound wins over its parts
        let sortedTerms = terms.sorted { $0.term.count > $1.term.count }

        var linked = [Bool](repeating: false, count: characters.count)
        var linkedTermIds = Set<Int>()
        var result: [Match] = []

        for tolerant in [false, true] {
            let foldedText = characters.map { fold($0, tolerant: tolerant) }

            for term in sortedTerms where !linkedTermIds.contains(term.id) {
                for variation in variations(of: term) {
                    // The tolerant pass only differs for terms containing a hyphen or space
                    if tolerant && !variation.contains(where: { $0 == "-" || $0.isWhitespace }) {
                        continue
                    }
                    let pattern = variation.map { fold($0, tolerant: tolerant) }
                    if let range = firstMatch(of: pattern, in: foldedText, characters: characters, linked: linked) {
                        for index in range { linked[index] = true }
                        linkedTermIds.insert(term.id)
                        result.append(Match(termId: term.id, range: range))
                        break
                    }
                }
            }
        }

        return result.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// The spellings a term can appear with: romanized, Japanese and hiragana.
    private static func variations(of term: VocabularyTerm) -> [String] {
        var variations = [term.term]
        if !term.japaneseName.isEmpty && term.japaneseName != term.term {
            variations.append(term.japaneseName)
        }
        if !term.hiraganaName.isEmpty && !variations.contains(term.hiraganaName) {
            variations.append(term.hiraganaName)
        }
        return variations.filter { !$0.isEmpty }
    }

    /// One character without case and diacritics; in the tolerant pass hyphens and whitespace become a space.
    private static func fold(_ character: Character, tolerant: Bool) -> String {
        if tolerant && (character == "-" || character.isWhitespace) {
            return " "
        }
        return String(character).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func firstMatch(of pattern: [String], in foldedText: [String], characters: [Character], linked: [Bool]) -> Range<Int>? {
        guard !pattern.isEmpty, pattern.count <= foldedText.count else { return nil }

        for start in 0...(foldedText.count - pattern.count) {
            let end = start + pattern.count
            guard foldedText[start..<end].elementsEqual(pattern),
                  !linked[start..<end].contains(true),
                  isWholeWord(start: start, end: end, in: characters) else {
                continue
            }
            return start..<end
        }
        return nil
    }

    private static func isWholeWord(start: Int, end: Int, in characters: [Character]) -> Bool {
        if start > 0 && isWordCharacter(characters[start - 1]) {
            return false
        }
        if end < characters.count && isWordCharacter(characters[end]) {
            return false
        }
        return true
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character == "-" || character.isLetter || character.isNumber
    }
}

// MARK: - Preview
#Preview {
    let sampleTerms = [
        VocabularyTerm(
            id: 1,
            term: "Kata",
            japaneseName: "型",
            hiraganaName: "かた",
            shortDescription: "Predetermined sequence of karate movements",
            definition: "A sequence of karate movements performed in a predetermined pattern against imaginary opponents.",
            category: "general",
            componentBreakdown: "型 (kata) - This single kanji character means 'form', 'shape', or 'mold'. It represents the concept of a fixed pattern or template that preserves traditional techniques and movements for future generations."
        ),
        VocabularyTerm(
            id: 7,
            term: "Zenkutsu-dachi",
            japaneseName: "前屈立",
            hiraganaName: "ぜんくつだち",
            shortDescription: "Forward stance with long, low position",
            definition: "Front stance; a long, low stance with most weight on the front leg.",
            category: "stances",
            componentBreakdown: "前 (zen) - 'front' or 'forward'; 屈 (kutsu) - 'bend' or 'crouch'; 立 (dachi/tachi) - 'stand' or 'stance'. Together they describe a stance where you stand forward with bent legs."
        )
    ]

    let sampleText = "This kata uses the zenkutsu-dachi stance and demonstrates basic kata principles."

    VStack {
        ClickableVocabularyText(text: sampleText, vocabularyTerms: sampleTerms)
            .padding()

        Text("The above text should have clickable terms in blue.")
            .font(.caption)
            .foregroundColor(.secondary)
    }
}
