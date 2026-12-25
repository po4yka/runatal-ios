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
                DisclosureGroup("Reading details") {
                    self.details
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("translation_reading_details")
            }
            if !self.state.tokenBreakdown.isEmpty {
                Divider()
                DisclosureGroup("Word by word", isExpanded: self.wordByWordBinding) {
                    self.breakdown
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("translation_word_by_word_button")
            }
        }
        .foregroundStyle(self.palette.textPrimary)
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
                DisclosureGroup("Dataset references") {
                    Text(self.state.attestationRefs.joined(separator: ", "))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ForEach(self.state.notes, id: \.self) { note in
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
                if !token.glyphToken.isEmpty {
                    Text(token.glyphToken)
                        .runicTextStyle(script: self.state.selectedScript, font: self.state.selectedFont, style: .title2)
                        .foregroundStyle(self.palette.runeText)
                        .textSelection(.enabled)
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
