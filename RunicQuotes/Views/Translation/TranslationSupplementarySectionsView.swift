//
//  TranslationSupplementarySectionsView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct TranslationSupplementarySectionsView: View {
    let state: TranslationUiState
    let palette: AppThemePalette
    let wordByWordBinding: Binding<Bool>

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            if self.state.translationMode == .translate, self.state.resolutionStatus != nil {
                Divider()
                DisclosureGroup {
                    self.details
                } label: {
                    self.disclosureLabel("Reading details")
                        .accessibilityIdentifier("translation_reading_details")
                }
            }
            if self.state.hasWordBreakdown {
                Divider()
                DisclosureGroup(isExpanded: self.wordByWordBinding) {
                    self.breakdown
                } label: {
                    self.disclosureLabel("Word by word")
                        .accessibilityIdentifier("translation_word_by_word_button")
                }
            }
        }
        .foregroundStyle(self.palette.textPrimary)
    }

    private func disclosureLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            if let diplomatic = self.state.diplomaticForm {
                self.row("Diplomatic spelling", diplomatic)
            }
            if let status = self.state.resolutionStatus, status.displayName != self.state.evidenceTier?.displayName {
                self.row("Reading", status.displayName)
            }
            if self.state.resolutionStatus == .unavailable || self.state.methodDisclosure != nil, let tier = self.state.evidenceTier {
                self.row("Evidence", tier.displayName)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(self.state.methodDisclosure == nil ? "translation_evidence_badge" : "translation_recorded_tier")
            }
            if let derivation = self.state.derivationKind {
                self.row("Method", derivation == .goldExample ? "Curated example" : derivation.displayName)
            }
            if let support = self.state.supportLevel {
                self.row("Support", support.displayName)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("translation_support_badge")
            }
            if !self.state.unresolvedTokens.isEmpty {
                self.row("Unresolved words", self.state.unresolvedTokens.joined(separator: ", "))
            }
            if !self.state.attestationRefs.isEmpty {
                DisclosureGroup {
                    Text(self.state.attestationRefs.joined(separator: ", "))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    self.disclosureLabel("Dataset references")
                }
            }
            ForEach(self.state.notes.enumerated(), id: \.offset) { _, note in
                Text(note)
                    .font(.callout)
                    .foregroundStyle(self.palette.textSecondary)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, DesignTokens.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var breakdown: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            ForEach(self.state.tokenBreakdown.enumerated(), id: \.offset) { index, token in
                if index > 0 { Divider() }
                Text(token.sourceToken)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if !token.glyphToken.isEmpty {
                    Text(token.glyphToken)
                        .runicTextStyle(script: self.state.selectedScript, font: self.state.selectedFont, style: .title2)
                        .foregroundStyle(self.palette.runeText)
                        .textSelection(.enabled)
                        .accessibilityLabel(RuneInfo.spokenReading(token.glyphToken, script: self.state.selectedScript))
                }
                if self.state.translationMode == .translate {
                    Text(token.resolutionStatus.displayName)
                        .font(.subheadline)
                        .foregroundStyle(self.palette.textSecondary)
                    if !token.normalizedToken.isEmpty {
                        self.row("Normalized", token.normalizedToken)
                    }
                    if !token.diplomaticToken.isEmpty {
                        self.row("Diplomatic", token.diplomaticToken)
                    }
                }
            }
        }
        .padding(.vertical, DesignTokens.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(self.palette.textSecondary)
            Text(value)
                .font(.callout)
                .textSelection(.enabled)
        }
    }
}
