//
//  VocabularyHeaderView.swift
//  Shōtōkan Kata
//
//  Created by Jens Lohmann on 07/10/2025.
//

import SwiftUI

struct VocabularyHeaderView: View {
    let term: VocabularyTerm

    var body: some View {
        VStack(spacing: 1) {
            // Main term and Japanese characters
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(term.term)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)

                    // Other spellings of the same word, e.g. "Also: Tachi" for Dachi
                    if let alternatives = term.alternativeSpellings, !alternatives.isEmpty {
                        Text(String(format: NSLocalizedString("vocabulary.detail.also_spelled", comment: "Also: <other spellings>"), alternatives.joined(separator: ", ")))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    HStack {
                        Text(term.japaneseName)
                            .font(.title3)
                            .fontWeight(.medium)
                            .foregroundColor(.primary)

                        Text("•")
                            .foregroundColor(.secondary)

                        Text(term.hiraganaName)
                            .font(.title3)
                            .foregroundColor(.secondary)
                    }
                }

                Spacer()

                // Speak button + Category icon
                HStack(spacing: 12) {
                    SpeakButton(text: term.hiraganaName)
                        .font(.title2)

                    Image(systemName: term.categoryType.systemImage)
                        .font(.title2)
                        .foregroundColor(.japaneseRed)
                }
            }

            // Short description
            HStack {
                Text(VocabularyEscape.displayText(term.shortDescription))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.leading)

                Spacer()
            }
        }
        .padding()
        .background(Color(.systemGray6))
    }
}

#Preview {
    VocabularyHeaderView(term: VocabularyTerm(
        id: 1,
        term: "Kata",
        japaneseName: "型",
        hiraganaName: "かた",
        shortDescription: "Predetermined sequence of karate movements",
        definition: "A sequence of karate movements performed in a predetermined pattern against imaginary opponents.",
        category: "general",
        componentBreakdown: "型 (kata) - This single kanji character means 'form', 'shape', or 'mold'. It represents the concept of a fixed pattern or template that preserves traditional techniques and movements for future generations."
    ))
}
