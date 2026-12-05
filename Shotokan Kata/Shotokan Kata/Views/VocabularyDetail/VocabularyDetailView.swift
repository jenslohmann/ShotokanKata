//
//  VocabularyDetailView.swift
//  Shōtōkan Kata
//
//  Created by Jens Lohmann on 07/10/2025.
//

import SwiftUI

struct VocabularyDetailView: View {
    let term: VocabularyTerm

    @EnvironmentObject var vocabularyService: VocabularyDataService

    var body: some View {
        VStack(spacing: 0) {
            VocabularyHeaderView(term: term)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Definition Section
                    VStack(alignment: .leading, spacing: 8) {
                        Text(NSLocalizedString("vocabulary.detail.definition", comment: "Definition"))
                            .font(.headline)
                            .foregroundColor(.primary)

                        Text(VocabularyEscape.displayText(term.definition))
                            .font(.body)
                            .foregroundColor(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding()
                    .background(Color(.systemBackground))
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)

                    // Component Breakdown Section
                    if let componentBreakdown = term.componentBreakdown {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(NSLocalizedString("vocabulary.detail.breakdown", comment: "Japanese Component Breakdown"))
                                .font(.headline)
                                .foregroundColor(.primary)

                            // The parts (e.g. "age" and "uke" in Age-uke) link to their own entries;
                            // the term itself is left out so it does not link to its own page
                            ClickableVocabularyText(
                                text: componentBreakdown,
                                vocabularyTerms: vocabularyService.vocabularyTerms.filter { $0.id != term.id }
                            )
                            .font(.body)
                            .foregroundColor(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                    }

                    // Used In Section: other terms built from this one (e.g. Age → Age-uke)
                    let compounds = vocabularyService.compounds(containing: term)
                    if !compounds.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(NSLocalizedString("vocabulary.detail.used_in", comment: "Used In"))
                                .font(.headline)
                                .foregroundColor(.primary)

                            ForEach(Array(compounds.enumerated()), id: \.element.id) { index, compound in
                                if index > 0 {
                                    Divider()
                                }
                                NavigationLink(destination: VocabularyDetailView(term: compound)) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(compound.term)
                                                .font(.body.weight(.bold))
                                                .foregroundColor(.japaneseRed)

                                            Text(VocabularyEscape.displayText(compound.shortDescription))
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                                .multilineTextAlignment(.leading)
                                        }

                                        Spacer()

                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                    }

                    // Category Section
                    VStack(alignment: .leading, spacing: 8) {
                        Text(NSLocalizedString("vocabulary.detail.category", comment: "Category"))
                            .font(.headline)
                            .foregroundColor(.primary)

                        HStack {
                            Image(systemName: term.categoryType.systemImage)
                                .foregroundColor(.japaneseRed)
                                .font(.title2)

                            Text(term.categoryType.displayName)
                                .font(.body)
                                .foregroundColor(.primary)

                            Spacer()
                        }
                    }
                    .padding()
                    .background(Color(.systemBackground))
                    .cornerRadius(12)
                    .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
        }
        .navigationTitle(term.term)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationView {
        VocabularyDetailView(term: VocabularyTerm(
            id: 1,
            term: "Kata",
            japaneseName: "型",
            hiraganaName: "かた",
            shortDescription: "Predetermined sequence of karate movements",
            definition: "A sequence of karate movements performed in a predetermined pattern against imaginary opponents. Kata is one of the three main pillars of karate training, along with kihon (basics) and kumite (sparring).",
            category: "general",
            componentBreakdown: "型 (kata) - This single kanji character means 'form', 'shape', or 'mold'. It represents the concept of a fixed pattern or template that preserves traditional techniques and movements for future generations."
        ))
    }
    .environmentObject(VocabularyDataService())
}
