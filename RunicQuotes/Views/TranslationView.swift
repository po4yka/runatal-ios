//
//  TranslationView.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

import SwiftData
import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

struct TranslationView: View {
    @StateObject private var viewModel: TranslationViewModel
    @State private var showAccuracyContext = false
    @State private var showProvenanceSheet = false
    @FocusState private var isInputFocused: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @EnvironmentObject private var featureDiscoveryController: FeatureDiscoveryController

    init(viewModel: TranslationViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Text(String(localized: "translation.nav.title"))
                    .font(.system(.largeTitle, design: .serif).weight(.medium))
                    .foregroundStyle(self.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                self.composer
                TranslationResultSectionView(
                    state: self.viewModel.state,
                    palette: self.palette,
                    saveAction: self.viewModel.saveToLibrary,
                    openSourcesAction: {
                        self.isInputFocused = false
                        self.showProvenanceSheet = true
                    },
                    transliterateAction: { self.modeBinding.wrappedValue = .transliterate },
                )
                TranslationSupplementarySectionsView(
                    state: self.viewModel.state,
                    palette: self.palette,
                    wordByWordBinding: Binding(
                        get: { self.viewModel.state.isWordByWordEnabled },
                        set: self.viewModel.setWordByWordEnabled,
                    ),
                )
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.bottom, DesignTokens.Spacing.xl)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("translation_view")
        .background(self.palette.background.ignoresSafeArea())
        .tint(self.palette.accent)
        .scrollDismissesKeyboard(.interactively)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if self.isInputFocused {
                    HStack {
                        Spacer()
                        Button("Done") { self.isInputFocused = false }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("translation_keyboard_done")
                    }
                    .padding(.horizontal, DesignTokens.Spacing.md)
                    .background(.bar)
                }
            }
        #endif
            .onAppear { self.viewModel.onAppear() }
            .onReceive(NotificationCenter.default.publisher(for: .preferencesDidChange).receive(on: RunLoop.main)) { _ in
                self.viewModel.onAppear()
            }
            .sheet(isPresented: self.$showProvenanceSheet) {
                TranslationProvenanceDetailSheet(provenance: self.viewModel.state.provenance)
            }
            .navigationDestination(isPresented: self.$showAccuracyContext) {
                TranslationAccuracyContextView()
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        self.isInputFocused = false
                        self.recordTranslationMethodExploration()
                        self.showAccuracyContext = true
                    } label: {
                        Label(String(localized: "translation.accuracy.title"), systemImage: "info.circle")
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityIdentifier("translation_accuracy_button")
                    ReaderSettingsButton()
                }
            }
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private var composer: some View {
        TranslationComposerSectionView(
            state: self.viewModel.state,
            palette: self.palette,
            tipRefreshID: self.featureDiscoveryController.refreshID,
            modeBinding: self.modeBinding,
            fidelityBinding: Binding(
                get: { self.viewModel.state.selectedFidelity },
                set: {
                    self.viewModel.selectFidelity($0)
                    self.recordTranslationMethodExploration()
                },
            ),
            youngerVariantBinding: Binding(
                get: { self.viewModel.state.selectedYoungerVariant },
                set: self.viewModel.selectYoungerVariant,
            ),
            inputBinding: Binding(
                get: { self.viewModel.state.inputText },
                set: self.viewModel.updateInputText,
            ),
            scriptBinding: Binding(
                get: { self.viewModel.state.selectedScript },
                set: self.viewModel.selectScript,
            ),
            isInputFocused: self.$isInputFocused,
            clearAction: self.viewModel.clearInput,
        )
    }

    private var modeBinding: Binding<TranslationMode> {
        Binding(
            get: { self.viewModel.state.translationMode },
            set: {
                self.isInputFocused = false
                self.viewModel.selectMode($0)
                self.recordTranslationMethodExploration()
            },
        )
    }

    private func recordTranslationMethodExploration() {
        FeatureDiscoveryEvents.translationAdjustedMethod.sendDonation()
        TranslationMethodTip().invalidate(reason: .actionPerformed)
    }
}

#Preview {
    NavigationStack {
        TranslationView(viewModel: TranslationViewModel.preview())
            .modelContainer(ModelContainerHelper.createPlaceholderContainer())
    }
    .environmentObject(FeatureDiscoveryController.preview())
}
