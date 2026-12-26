//
//  QuoteCardSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

extension QuoteUiState {
    var hasReading: Bool {
        guard let result = self.currentTranslation ?? self.savedTranslationArtifact else { return false }
        return !result.normalizedForm.isEmpty || !result.diplomaticForm.isEmpty
    }

    var isInscription: Bool {
        self.runicPresentationSource == .structuredTranslation && self.runicEvidenceTier == .attested
            && self.currentTranslation?.isRecordedInscription == true
    }

    var renderingLabel: String {
        guard self.isRunicRenderingAvailable else { return "Unavailable" }
        switch self.runicPresentationSource {
        case .structuredTranslation:
            switch self.runicEvidenceTier {
            case .attested:
                return self.isInscription ? "Inscription" : "Attested reading"
            case .reconstructed: return "Reconstruction"
            case .approximate: return "Approximation"
            case .unsupported, nil: return "Translation"
            }
        case .structuredTranscription: return "Transcription"
        case .mixedAdaptation: return "Partial adaptation"
        case .savedHistoricalArtifact: return "Saved result"
        case .savedRunicText: return "Saved runes"
        case .storedTransliteration, .liveTransliteration: return "Transliteration"
        }
    }
}

struct QuoteCardSectionView: View {
    let state: QuoteUiState
    let palette: AppThemePalette
    @Environment(\.dynamicTypeSize) private var size
    @State private var showingSource = false
    @State private var showingEvidence = false
    @State private var showingReading = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            self.inscription
            HStack(spacing: DesignTokens.Spacing.xxs) {
                Rectangle().frame(width: 26, height: 1)
                Rectangle().frame(width: 1, height: 7).rotationEffect(.degrees(35))
            }
            .foregroundStyle(self.palette.accent)
            .accessibilityHidden(true)
            Text(self.state.latinText)
                .font(.system(self.state.latinText.count > 92 ? .title2 : .title, design: .serif))
                .foregroundStyle(self.palette.textPrimary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Quote")
                .accessibilityValue(self.state.latinText)
                .accessibilityIdentifier("quoteText")
            Text(self.state.author)
                .font(.system(.title3, design: .serif).italic())
                .foregroundStyle(self.palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Author")
                .accessibilityValue(self.state.author)
                .accessibilityIdentifier("authorText")
            self.references
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quote_card")
    }

    private var inscription: some View {
        Group {
            if self.state.isRunicRenderingAvailable {
                Text(self.state.runicText)
                    .runicTextStyle(
                        script: self.state.currentScript,
                        font: self.state.currentFont,
                        style: .title,
                        minSize: self.state.runicText.count < 56 ? 34 : 27,
                    )
                    .lineSpacing(DesignTokens.Spacing.xxs)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("Runic rendering unavailable", systemImage: "exclamationmark.triangle")
            }
        }
        .foregroundStyle(self.palette.runeText)
        .accessibilityIdentifier("runic_text")
        .accessibilityLabel(self.state.isRunicRenderingAvailable ? "Runic text" : "Runic rendering unavailable")
        .accessibilityValue(self.state.isRunicRenderingAvailable ? RuneInfo.spokenReading(self.state.runicText, script: self.state.currentScript) : "")
    }

    private var references: some View {
        let layout = self.size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.lg))
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            layout {
                if let source = self.state.quoteSource, !source.isEmpty {
                    Button { self.showingSource = true } label: {
                        HStack(spacing: DesignTokens.Spacing.xxs) {
                            Text(QuoteSourceSheet.title(for: source)).foregroundStyle(self.palette.accent)
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(self.palette.accent).accessibilityHidden(true)
                        }.frame(minHeight: 44)
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("quote_source_button")
                    .sheet(isPresented: self.$showingSource) { QuoteSourceSheet(source: source) }
                }
                if self.state.hasReading {
                    Button { self.showingReading.toggle() } label: {
                        Text(self.showingReading ? "Hide reading" : "Show reading")
                            .foregroundStyle(self.palette.textSecondary)
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("quote_reading_button")
                }
            }
            if self.showingReading, let result = self.state.currentTranslation ?? self.state.savedTranslationArtifact {
                if !result.normalizedForm.isEmpty {
                    Text("Normalized").font(.caption).accessibilityAddTraits(.isHeader)
                    Text(result.normalizedForm).font(.system(.body, design: .serif).italic())
                }
                if !result.diplomaticForm.isEmpty, result.diplomaticForm != result.normalizedForm {
                    Text("Diplomatic").font(.caption).accessibilityAddTraits(.isHeader)
                    Text(result.diplomaticForm).font(.system(.body, design: .serif))
                }
            }
            if let result = self.state.currentTranslation, !result.provenance.isEmpty {
                Button { self.showingEvidence = true } label: {
                    HStack(spacing: DesignTokens.Spacing.xxs) {
                        Text(self.state.isInscription ? "About this inscription" : (result.primaryEvidenceLabel ?? "Rendering sources"))
                            .multilineTextAlignment(.leading)
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                    .foregroundStyle(self.palette.accent)
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("Rendering sources")
                .accessibilityValue(result.primaryEvidenceLabel ?? "")
                .accessibilityIdentifier("quote_evidence_button")
                .sheet(isPresented: self.$showingEvidence) {
                    TranslationProvenanceDetailSheet(provenance: result.provenance)
                }
            } else if let artifact = self.state.savedTranslationArtifact {
                Text(self.state.runicPresentationSource.evidenceLabel(artifact.evidenceTier))
                SavedAssessmentSourcesButton(artifact: artifact)
                    .frame(minHeight: 44)
            }
            if !self.state.runicWarnings.isEmpty {
                Text(self.state.runicWarnings.joined(separator: "\n"))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("runic_rendering_warning")
            }
        }
        .font(.footnote)
        .foregroundStyle(self.palette.textSecondary)
        .buttonStyle(.borderless)
    }
}
