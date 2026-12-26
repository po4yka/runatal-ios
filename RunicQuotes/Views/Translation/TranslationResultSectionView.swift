//
//  TranslationResultSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import Accessibility
import SwiftUI
#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

struct TranslationResultSectionView: View {
    let state: TranslationUiState
    let palette: AppThemePalette
    let saveAction: () -> Void
    let openSourcesAction: () -> Void
    let transliterateAction: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var copyConfirmation: UUID?

    private var copied: Bool { self.copyConfirmation != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            if self.state.resolutionStatus == .unavailable {
                Text("No supported translation")
                    .font(DesignTokens.Typography.sectionTitle)
                    .foregroundStyle(self.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            } else if !self.state.outputText.isEmpty {
                self.reading
            }
            if let error = self.state.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(self.palette.error)
            }
            self.evidence
            self.guidance
            if self.state.resolutionStatus == .unavailable {
                Button(action: self.transliterateAction) {
                    Text("Transliterate instead")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("translation_try_transliteration")
            } else if !self.state.outputText.isEmpty {
                self.actions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: self.state.errorMessage ?? self.state.successMessage) { _, message in
            if let message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
        .onChange(of: self.state.outputText) { self.copyConfirmation = nil }
        .task(id: self.copyConfirmation) {
            guard self.copied else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self.copyConfirmation = nil
        }
    }

    private var reading: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(self.state.outputText)
                .runicTextStyle(script: self.state.selectedScript, font: self.state.selectedFont, style: .largeTitle, minSize: 36)
                .foregroundStyle(self.palette.runeText)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .accessibilityLabel(RuneInfo.spokenReading(self.state.outputText, script: self.state.selectedScript))
                .accessibilityIdentifier("translation_output_text")
            if let normalized = self.state.normalizedForm {
                Text(normalized)
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(self.palette.textSecondary)
                    .textSelection(.enabled)
                    .accessibilityLabel("Normalized reading, \(normalized)")
            }
        }
    }

    @ViewBuilder
    private var evidence: some View {
        if let tier = self.state.evidenceTier {
            let layout = self.dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.md))
            layout {
                if self.state.resolutionStatus != .unavailable {
                    Text(self.state.methodDisclosure ?? tier.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(self.palette.textPrimary)
                        .accessibilityIdentifier("translation_evidence_badge")
                }
                if !self.state.provenance.isEmpty {
                    Button(action: self.openSourcesAction) {
                        Label("Sources", systemImage: "books.vertical")
                            .font(.subheadline.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("translation_sources_button")
                }
            }
            if let source = self.state.primarySourceLabel {
                Text(source)
                    .font(.footnote)
                    .foregroundStyle(self.palette.textSecondary)
                    .accessibilityIdentifier("translation_primary_source_label")
            }
        }
    }

    private var guidance: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            if self.state.selectedScript == .cirth {
                Text("Cirth is a fictional script. Copied runes use private-use characters and need a compatible font.")
            }
            if self.state.hasUnverifiedGrammar {
                Text("Sources support individual words. The grammar of this phrase is unverified.")
            }
            if !self.state.unresolvedTokens.isEmpty {
                Text("Unresolved words: \(self.state.unresolvedTokens.joined(separator: ", "))")
            }
            ForEach(self.state.userFacingWarnings.enumerated(), id: \.offset) { _, warning in
                Text(warning)
            }
            if self.state.userFacingWarnings.isEmpty {
                if let suggestion = self.state.fallbackSuggestion {
                    Text(suggestion)
                } else if self.state.translationMode == .transliterate, !self.state.outputText.isEmpty {
                    Text("Transliteration keeps the original words and changes the script.")
                } else if self.state.evidenceTier == .reconstructed, self.state.readingSource == .structuredTranslation {
                    Text("This reading is inferred from the sources. No matching inscription has been verified.")
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(self.palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        let accessible = self.dynamicTypeSize.isAccessibilitySize
        let shape = RoundedRectangle(cornerRadius: accessible ? DesignTokens.CornerRadius.md : 24, style: .continuous)
        let layout = self.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DesignTokens.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.sm))
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            layout {
                Button(action: self.copyOutput) {
                    Label(self.copied ? "Copied" : "Copy", systemImage: self.copied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(self.palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("translation_copy_button")
                if !self.dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                Button(action: self.saveAction) {
                    Label(self.state.didSave ? "In Library" : "Add to Library", systemImage: self.state.didSave ? "checkmark" : "plus")
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(self.palette.background)
                        .padding(.horizontal, DesignTokens.Spacing.sm)
                        .frame(maxWidth: accessible ? .infinity : nil, minHeight: 44)
                        .padding(.vertical, accessible ? DesignTokens.Spacing.sm : DesignTokens.Spacing.xxs)
                        .background(self.palette.accent, in: shape)
                        .contentShape(shape)
                }
                .buttonStyle(.plain)
                .disabled(!self.state.canSave || self.state.didSave)
                .accessibilityIdentifier("translation_save_button")
            }
            if let message = self.state.successMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(self.palette.textSecondary)
            }
        }
    }

    private func copyOutput() {
        #if canImport(UIKit)
            UIPasteboard.general.string = self.state.outputText
        #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(self.state.outputText, forType: .string)
        #endif
        Haptics.trigger(.saveOrShare)
        self.copyConfirmation = UUID()
        AccessibilityNotification.Announcement("Copied").post()
    }
}
