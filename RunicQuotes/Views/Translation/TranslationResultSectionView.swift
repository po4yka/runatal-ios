//
//  TranslationResultSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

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
    @State private var copied = false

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
                Button("Transliterate instead", action: self.transliterateAction)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("translation_try_transliteration")
            } else if !self.state.outputText.isEmpty {
                self.actions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: self.state.outputText) { self.copied = false }
        .task(id: self.copied) {
            guard self.copied else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self.copied = false
        }
    }

    private var reading: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(self.state.outputText)
                .runicTextStyle(script: self.state.selectedScript, font: self.state.selectedFont, style: .largeTitle, minSize: 36)
                .foregroundStyle(self.palette.runeText)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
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
                        HStack(spacing: DesignTokens.Spacing.xxs) {
                            Text("Sources")
                            Image(systemName: "chevron.right")
                                .font(.caption)
                        }
                        .font(.subheadline.weight(.medium))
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
            ForEach(self.state.userFacingWarnings, id: \.self) { warning in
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
        let layout = self.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DesignTokens.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.sm))
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            layout {
                Button(action: self.copyOutput) {
                    Label(self.copied ? "Copied" : "Copy", systemImage: self.copied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(self.palette.textPrimary)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("translation_copy_button")
                if !self.dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                Button(action: self.saveAction) {
                    Label(self.state.didSave ? "Saved" : "Save", systemImage: self.state.didSave ? "bookmark.fill" : "bookmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(self.palette.background)
                        .padding(.horizontal, DesignTokens.Spacing.sm)
                        .frame(minHeight: 44)
                        .padding(.vertical, DesignTokens.Spacing.xxs)
                        .background(self.palette.accent, in: Capsule())
                        .contentShape(Capsule())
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
        self.copied = true
    }
}
