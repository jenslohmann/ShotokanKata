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
            Text(VocabularyEscape.displayText(text))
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
        // Escape markers ("~ude") are not displayed; match ranges refer to the displayed text
        var attributedString = AttributedString(VocabularyEscape.displayText(text))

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

// MARK: - Escaping Non-Japanese Words

/// Marks words in the data that must not link to the vocabulary.
///
/// An ordinary English or Danish word that is spelled like a vocabulary term can be written with a
/// leading "~" in the data, e.g. "Knytnæven bliver ~ude" (Danish "ude" = outside, not Japanese
/// ude = arm). The word is never linked, and the "~" is never displayed. A "~" that is not directly
/// followed by a letter (e.g. "~50 seconds") is shown as it is.
///
/// Use `displayText(_:)` wherever such a text is shown without `ClickableVocabularyText`.
enum VocabularyEscape {
    static let marker: Character = "~"

    /// The text as it is displayed: escape markers removed.
    static func displayText(_ text: String) -> String {
        guard text.contains(marker) else { return text }
        return String(parse(text).characters)
    }

    /// The displayed characters, and for each whether it belongs to an escaped word.
    static func parse(_ text: String) -> (characters: [Character], escaped: [Bool]) {
        let raw = Array(text)
        var characters: [Character] = []
        var escaped: [Bool] = []
        characters.reserveCapacity(raw.count)
        escaped.reserveCapacity(raw.count)

        var inEscapedWord = false
        var index = 0
        while index < raw.count {
            let character = raw[index]
            if character == marker && index + 1 < raw.count && raw[index + 1].isLetter {
                // Drop the marker; the word that follows is escaped
                inEscapedWord = true
                index += 1
                continue
            }
            if inEscapedWord && !isVocabularyWordCharacter(character) {
                inEscapedWord = false
            }
            characters.append(character)
            escaped.append(inEscapedWord)
            index += 1
        }
        return (characters, escaped)
    }
}

/// Letters, digits and the hyphen form words; a hyphenated compound such as "age-uke" is one word.
private func isVocabularyWordCharacter(_ character: Character) -> Bool {
    character == "-" || character.isLetter || character.isNumber
}

// MARK: - Vocabulary Matching

/// Finds vocabulary terms in a text.
///
/// - Words escaped with "~" (see `VocabularyEscape`) are never linked.
/// - Matching ignores case and diacritics, so "kosa-dachi" finds "Kōsa-dachi".
/// - Only whole words match, and a hyphen counts as part of a word, so "Uke" is not found inside
///   "age-uke". The hyphens in the kata data therefore decide how words group: "Hidari ashi-dachi"
///   links Hidari + Ashi-dachi, while "Hidari-ashi zenkutsu" links Hidari-ashi + Zenkutsu.
/// - Hyphens and spaces count as the same inside a term, so "mae empi-uchi" finds "Mae-empi-uchi" and
///   "Hiza-age-ate" finds "Hiza age-ate". For each term the exact spelling is tried first.
/// - Longer terms are matched before shorter ones, so "yoko-geri keage" links Yoko-geri-keage rather
///   than Yoko-geri + Keage. Text that is already linked is never linked again, and each term is
///   linked at most once (its first occurrence).
struct VocabularyMatcher {
    struct Match: Equatable {
        let termId: Int
        /// Range in `Character` offsets of the displayed text, `VocabularyEscape.displayText(text)`.
        let range: Range<Int>
    }

    static func matches(in text: String, terms: [VocabularyTerm]) -> [Match] {
        let (characters, escaped) = VocabularyEscape.parse(text)
        guard !characters.isEmpty else { return [] }

        // Longest terms first, so a compound wins over its parts
        let sortedTerms = terms.sorted { $0.term.count > $1.term.count }

        let exactText = characters.map { fold($0, tolerant: false) }
        let tolerantText = characters.map { fold($0, tolerant: true) }

        // Escaped words count as already linked, so no term can use them
        var linked = escaped
        var result: [Match] = []

        for term in sortedTerms {
            if let range = firstMatch(of: term, exactText: exactText, tolerantText: tolerantText, characters: characters, linked: linked) {
                for index in range { linked[index] = true }
                result.append(Match(termId: term.id, range: range))
            }
        }

        return result.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// The first unlinked whole-word occurrence of a term: exact spellings first, then with hyphens and spaces treated as the same.
    private static func firstMatch(of term: VocabularyTerm, exactText: [String], tolerantText: [String], characters: [Character], linked: [Bool]) -> Range<Int>? {
        let termVariations = variations(of: term)
        for tolerant in [false, true] {
            for variation in termVariations {
                // The tolerant comparison only differs for spellings containing a hyphen or space
                if tolerant && !variation.contains(where: { $0 == "-" || $0.isWhitespace }) {
                    continue
                }
                let pattern = variation.map { fold($0, tolerant: tolerant) }
                let foldedText = tolerant ? tolerantText : exactText
                if let range = firstMatch(of: pattern, in: foldedText, characters: characters, linked: linked) {
                    return range
                }
            }
        }
        return nil
    }

    /// The spellings a term can appear with: romanized (including alternative spellings), Japanese and hiragana.
    private static func variations(of term: VocabularyTerm) -> [String] {
        var variations = term.allSpellings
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
        if start > 0 && isVocabularyWordCharacter(characters[start - 1]) {
            return false
        }
        if end < characters.count && isVocabularyWordCharacter(characters[end]) {
            return false
        }
        return true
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
