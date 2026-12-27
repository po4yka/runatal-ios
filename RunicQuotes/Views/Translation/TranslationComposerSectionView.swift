//
//  TranslationComposerSectionView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftUI

struct TranslationComposerSectionView: View {
    let state: TranslationUiState
    let palette: AppThemePalette
    let tipRefreshID: UUID
    let modeBinding: Binding<TranslationMode>
    let fidelityBinding: Binding<TranslationFidelity>
    let youngerVariantBinding: Binding<YoungerFutharkVariant>
    let inputBinding: Binding<String>
    let scriptBinding: Binding<RunicScript>
    let makeDefault: () -> Void
    let isInputFocused: FocusState<Bool>.Binding
    let clearAction: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @ScaledMetric(relativeTo: .title2) private var editorHeight: CGFloat = 84

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            self.methodSelector
            self.sourceHeader
            self.editor
            if self.state.inputText.isEmpty, !self.isInputFocused.wrappedValue {
                self.examples
            }
            Divider().overlay(self.palette.separator)
            self.options
            if self.state.inputText.isEmpty, !self.isInputFocused.wrappedValue {
                RunicInlineTip(
                    tip: TranslationMethodTip(),
                    palette: self.palette,
                    refreshID: self.tipRefreshID,
                    accessibilityIdentifier: "tip_translation_method",
                )
            }
        }
    }

    private var methodSelector: some View {
        let layout = self.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DesignTokens.Spacing.xxs))
            : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.xxs))
        return layout {
            ForEach(TranslationMode.allCases) { mode in
                let selected = self.state.translationMode == mode
                Button {
                    if !selected { self.modeBinding.wrappedValue = mode }
                } label: {
                    Text(mode.displayName)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? self.palette.accent : self.palette.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            selected ? self.palette.background : .clear,
                            in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm),
                        )
                        .overlay {
                            TranslationModeOutline(
                                selected: selected,
                                differentiateWithoutColor: self.differentiateWithoutColor,
                                color: self.palette.textPrimary,
                            )
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(selected ? "Selected" : "Not selected")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("translation_mode_\(mode.rawValue)")
            }
        }
        .padding(DesignTokens.Spacing.xxs)
        .background(self.palette.groupedBG, in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.md))
    }

    private var sourceHeader: some View {
        let layout = self.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DesignTokens.Spacing.xxs))
            : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.xs))
        return layout {
            if let banner = state.sourceLanguageBanner {
                Text("English only")
                    .accessibilityLabel(banner)
                    .accessibilityIdentifier("translation_source_language_banner")
            } else {
                Text("Source text")
            }
            HStack(spacing: DesignTokens.Spacing.xs) {
                if !self.dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                let excess = self.state.inputText.count - AppConstants.maxTranslationInputLength
                if excess > 0 {
                    Text("\(excess) over limit")
                        .monospacedDigit()
                        .foregroundStyle(self.palette.error)
                        .accessibilityLabel("\(excess) characters over the limit")
                } else {
                    Text("\(self.state.inputText.count) / \(AppConstants.maxTranslationInputLength)")
                        .monospacedDigit()
                        .accessibilityLabel("\(self.state.remainingCharacters) characters left")
                }
                if !self.state.inputText.isEmpty {
                    Button(action: self.clearAction) {
                        Label("Clear", systemImage: "xmark.circle")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("translation_clear_button")
                }
            }
        }
        .frame(minHeight: 44)
        .font(.footnote.weight(.medium))
        .foregroundStyle(self.palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var editor: some View {
        TextEditor(text: self.inputBinding)
            .focused(self.isInputFocused)
            .scrollContentBackground(.hidden)
            .foregroundStyle(self.palette.textPrimary)
            .frame(height: self.editorHeight)
            .overlay(alignment: .topLeading) {
                if self.state.inputText.isEmpty {
                    Text("Enter a phrase")
                        .foregroundStyle(self.palette.textSecondary)
                        .padding(.top, DesignTokens.Spacing.xs)
                        .padding(.horizontal, DesignTokens.Spacing.xxs)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .font(.system(.title2, design: .serif))
            .accessibilityLabel("Source text")
            .accessibilityHint("Enter up to \(AppConstants.maxTranslationInputLength) characters.")
            .accessibilityIdentifier("translation_input_editor")
    }

    private var examplePhrases: [String] {
        switch self.state.selectedScript {
        case .elder: ["Wolf", "Harja"]
        case .younger: ["Wolf", "The wolf hunts at night"]
        case .cirth: ["Under the mountain"]
        }
    }

    private var examples: some View {
        let layout = self.dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: DesignTokens.Spacing.lg))
        return layout {
            ForEach(self.examplePhrases, id: \.self) { example in
                Button {
                    self.inputBinding.wrappedValue = example
                } label: {
                    Text(example)
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityHint("Use this example")
            }
        }
    }

    private var options: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                self.scriptMenu.fixedSize()
                Spacer(minLength: 0)
                self.fidelityMenu.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                self.scriptMenu
                self.fidelityMenu
            }
        }
    }

    private var scriptMenu: some View {
        ScriptMenu(selectedScript: self.scriptBinding, identifier: "translation_script_selector", makeDefault: self.makeDefault)
    }

    @ViewBuilder
    private var fidelityMenu: some View {
        if self.state.translationMode == .translate {
            Menu {
                Picker("Fidelity", selection: self.fidelityBinding) {
                    ForEach(TranslationFidelity.allCases) { fidelity in
                        Text(fidelity.displayName).tag(fidelity)
                    }
                }
                if self.state.selectedScript == .younger {
                    Picker("Variant", selection: self.youngerVariantBinding) {
                        ForEach(YoungerFutharkVariant.allCases) { variant in
                            Text(variant.displayName).tag(variant)
                        }
                    }
                }
            } label: {
                HStack(spacing: DesignTokens.Spacing.xxs) {
                    Text(self.fidelityLabel)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.medium))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(self.state.selectedScript == .younger ? "Fidelity and variant" : "Fidelity")
            .accessibilityValue(self.fidelityLabel)
            .accessibilityIdentifier("translation_fidelity_menu")
        }
    }

    private var fidelityLabel: String {
        self.state.selectedScript == .younger
            ? "\(self.state.selectedFidelity.displayName) · \(self.state.selectedYoungerVariant.displayName)"
            : self.state.selectedFidelity.displayName
    }
}

struct TranslationModeOutline: View {
    let selected: Bool
    let differentiateWithoutColor: Bool
    let color: Color

    var body: some View {
        if self.selected, self.differentiateWithoutColor {
            RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.sm)
                .strokeBorder(self.color, lineWidth: 2)
        }
    }
}
