//
//  VocabularyDataService.swift
//  Shōtōkan Kata
//
//  Created by Jens Lohmann on 07/10/2025.
//

import Foundation

// MARK: - Vocabulary Data Service
class VocabularyDataService: ObservableObject {
    @Published var vocabularyTerms: [VocabularyTerm] = []

    init() {
        loadVocabulary()
    }

    private func loadVocabulary() {
        guard let url = Bundle.main.url(forResource: "vocabulary", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let vocabularyResponse = try? JSONDecoder().decode(VocabularyResponse.self, from: data) else {
            print("Warning: Could not load vocabulary.json from bundle")
            return
        }

        vocabularyTerms = ContentTranslationService.localize(vocabularyResponse.vocabularyTerms).sorted { $0.term < $1.term }
    }

    // MARK: - Helper Methods
    func termsByCategory(_ category: VocabularyCategory) -> [VocabularyTerm] {
        vocabularyTerms.filter { $0.categoryType == category }
    }

    func searchTerms(_ searchText: String) -> [VocabularyTerm] {
        if searchText.isEmpty {
            return vocabularyTerms
        }
        return vocabularyTerms.filter {
            $0.allSpellings.contains { $0.localizedCaseInsensitiveContains(searchText) } ||
            $0.japaneseName.localizedCaseInsensitiveContains(searchText) ||
            $0.hiraganaName.localizedCaseInsensitiveContains(searchText) ||
            VocabularyEscape.displayText($0.definition).localizedCaseInsensitiveContains(searchText)
        }
    }

    func categoriesWithTerms() -> [VocabularyCategory] {
        let categories = Set(vocabularyTerms.map { $0.categoryType })
        return VocabularyCategory.allCases.filter { categories.contains($0) }
    }

    /// Other vocabulary terms that contain this term as a part, e.g. Age → Age-uke, Age-zuki, Shutō-age-uke.
    func compounds(containing term: VocabularyTerm) -> [VocabularyTerm] {
        VocabularyComponents.compounds(containing: term, in: vocabularyTerms)
    }
}

// MARK: - Vocabulary Components

/// Finds which vocabulary terms are built from other terms.
///
/// A term is split into words at hyphens and spaces, ignoring case and diacritics
/// ("Hiza age-ate" → hiza, age, ate). Term A is part of term B when A's words appear in B as a
/// consecutive run, so "Age" is part of "Age-uke" and "Hiza age-ate", but "Dan" is not part of
/// "Chūdan". When the part is not B's first word, its first sound may also be voiced as is usual in
/// Japanese compounds (rendaku), so "Kamae" is part of "Koshi-gamae" and "Tsuki" of "Oi-zuki".
/// Alternative spellings count on both sides, so "Dachi" (also "Tachi") is part of every "-dachi" stance.
/// Compounds written as one word ("Keage") cannot be split this way; they list their parts in the
/// data instead (`components`), so "Age" is also part of "Keage".
enum VocabularyComponents {
    static func compounds(containing term: VocabularyTerm, in terms: [VocabularyTerm]) -> [VocabularyTerm] {
        let parts = term.allSpellings.map(words(of:)).filter { !$0.isEmpty }
        guard !parts.isEmpty else { return [] }
        let partKeys = Set(parts.map { $0.joined(separator: " ") })

        return terms
            .filter { other in
                guard other.id != term.id else { return false }

                // Parts listed explicitly in the data
                if let components = other.components,
                   components.contains(where: { partKeys.contains(words(of: $0).joined(separator: " ")) }) {
                    return true
                }

                // Parts found in hyphenated or spaced compounds
                return other.allSpellings.map(words(of:)).contains { whole in
                    parts.contains { part in whole.count > part.count && contains(whole, part) }
                }
            }
            .sorted { $0.term.localizedCaseInsensitiveCompare($1.term) == .orderedAscending }
    }

    static func words(of text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func contains(_ whole: [String], _ part: [String]) -> Bool {
        guard part.count <= whole.count, let first = part.first else { return false }
        let voicedFirst = rendaku(first)

        for start in 0...(whole.count - part.count) {
            let firstMatches = whole[start] == first || (start > 0 && whole[start] == voicedFirst)
            if firstMatches && whole[(start + 1)..<(start + part.count)].elementsEqual(part.dropFirst()) {
                return true
            }
        }
        return false
    }

    /// The word with its first sound voiced, as in compounds: kamae → gamae, tsuki → zuki, tachi → dachi.
    private static func rendaku(_ word: String) -> String? {
        let voicing: [(String, String)] = [("ts", "z"), ("ch", "j"), ("sh", "j"), ("k", "g"), ("t", "d"), ("s", "z"), ("h", "b")]
        for (unvoiced, voiced) in voicing where word.hasPrefix(unvoiced) {
            return voiced + word.dropFirst(unvoiced.count)
        }
        return nil
    }
}
