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
    @State private var selectedSources: Sources?
    @FocusState private var isInputFocused: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @EnvironmentObject private var navigation: QuoteNavigationCoordinator
    @EnvironmentObject private var featureDiscoveryController: FeatureDiscoveryController

    private struct Sources: Identifiable {
        let id = UUID()
        let entries: [TranslationProvenanceEntry]
    }

    init(viewModel: @autoclosure @escaping () -> TranslationViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Text(String(localized: "translation.nav.title"))
                    .font(.system(.largeTitle, design: .serif).weight(.medium))
                    .foregroundStyle(self.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                self.composer
                if self.viewModel.state.canSave, !self.viewModel.state.didSave {
                    DisclosureGroup("Author and collection") {
                        TextField("Anonymous", text: Binding(get: { self.viewModel.state.author }, set: self.viewModel.updateAuthor))
                            .accessibilityLabel("Author").frame(minHeight: 44)
                        Picker("Collection", selection: Binding(get: { self.viewModel.state.collection }, set: self.viewModel.updateCollection)) {
                            ForEach(QuoteCollection.allCases.filter { $0 != .all }) { Text($0.displayName).tag($0) }
                        }.pickerStyle(.menu)
                    }
                }
                TranslationResultSectionView(
                    state: self.viewModel.state,
                    palette: self.palette,
                    saveAction: self.viewModel.saveToLibrary,
                    openSourcesAction: {
                        self.isInputFocused = false
                        self.selectedSources = Sources(entries: self.viewModel.state.provenance)
                    },
                    transliterateAction: { self.modeBinding.wrappedValue = .transliterate },
                )
                if let id = self.viewModel.state.savedQuoteID {
                    Button("Open passage", systemImage: "book") {
                        self.navigation.openQuote(id: id, script: self.viewModel.state.selectedScript, mode: nil, collection: nil)
                    }.frame(minHeight: 44)
                }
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
                        Button {
                            self.isInputFocused = false
                        } label: {
                            Text("Done")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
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
            .onReceive(NotificationCenter.default.publisher(for: .libraryDidChange).receive(on: RunLoop.main)) { _ in
                self.viewModel.refreshSavedQuote()
            }
            .sheet(item: self.$selectedSources) { sources in
                TranslationProvenanceDetailSheet(provenance: sources.entries)
            }
            .navigationDestination(isPresented: self.$showAccuracyContext) {
                TranslationAccuracyContextView(script: self.viewModel.state.selectedScript)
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
            makeDefault: self.viewModel.makeDefault,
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
    .environmentObject(QuoteNavigationCoordinator.preview())
}
