//
//  QuoteView.swift
//  RunicQuotes
//
//  Created by Claude on 07.10.25.
//

import Combine
import SwiftUI
import TipKit

struct QuoteView: View {
    @StateObject private var viewModel: QuoteViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @Environment(\.dynamicTypeSize) private var size
    @EnvironmentObject private var navigationCoordinator: QuoteNavigationCoordinator
    @EnvironmentObject private var featureDiscoveryController: FeatureDiscoveryController
    @Environment(\.dismiss) private var dismiss
    @State private var isVisible = false
    @State private var didOpenPassage = false
    @State private var showShare = false
    @State private var showInspector = false
    @State private var pendingDeleteID: UUID?
    @State private var editingQuote: QuoteRecord?

    private let passageID: UUID?
    private let createEditQuoteViewBuilder: CreateEditQuoteViewBuilder

    init(viewModel: QuoteViewModel, passageID: UUID? = nil, createEditQuoteViewBuilder: CreateEditQuoteViewBuilder) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.passageID = passageID
        self.createEditQuoteViewBuilder = createEditQuoteViewBuilder
    }

    private var state: QuoteUiState { self.viewModel.state }
    private var palette: AppThemePalette { .themed(self.runicTheme, for: self.colorScheme) }

    var body: some View {
        self.reader
            .background(self.palette.background.ignoresSafeArea())
            .tint(self.palette.accent)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar {
                if self.passageID == nil {
                    ToolbarItem(placement: .navigation) {
                        self.collectionMenu
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if self.state.currentQuoteID != nil, self.state.errorMessage == nil { self.more }
                    ReaderSettingsButton()
                }
            }
            .sheet(isPresented: self.$showShare) {
                NavigationStack { self.share }
            }
            .sheet(isPresented: self.$showInspector) {
                PassageRunesView(state: self.state, palette: self.palette)
            }
            .sheet(item: self.$editingQuote) { record in
                NavigationStack {
                    self.createEditQuoteViewBuilder.makeView(mode: .edit(record), onSaved: self.viewModel.onQuoteSaved)
                }
            }
            .alert("Could not save changes", item: Binding(
                get: { self.state.actionErrorMessage },
                set: { if $0 == nil { self.viewModel.dismissActionError() } },
            )) { _ in
                if self.viewModel.canRetry {
                    Button("Try again", action: self.viewModel.retryLastAction)
                }
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
            .alert("Delete quote?", item: self.$pendingDeleteID) { id in
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    Task { await self.viewModel.deleteQuote(ifCurrent: id) }
                }
            } message: { _ in
                Text("You can restore this passage from the Library archive for 30 days. Runatal clears it the next time the library opens after that.")
            }
            .task {
                self.isVisible = true
                self.viewModel.onAppear(
                    isLibraryDetail: self.passageID != nil,
                    initialPassageID: self.didOpenPassage ? nil : self.passageID,
                )
                self.didOpenPassage = true
                self.consumeRoute()
            }
            .onChange(of: self.state.archived) { _, archived in
                guard let archived else { return }
                self.navigationCoordinator.recentlyArchived = archived
                self.viewModel.clearArchiveFeedback()
                if self.passageID != nil { self.dismiss() }
            }
            .onDisappear {
                self.isVisible = false
                self.viewModel.onDisappear()
                if self.passageID == nil { self.featureDiscoveryController.updateHomeQuoteReady(false) }
            }
    }

    private var reader: some View {
        self.page
            .onChange(of: self.scenePhase) { _, phase in
                if phase == .active { self.viewModel.onCalendarDayChanged() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                self.viewModel.onCalendarDayChanged()
            }
            .onReceive(NotificationCenter.default.publisher(for: .preferencesDidChange).receive(on: RunLoop.main)) { _ in
                self.viewModel.onPreferencesChanged()
            }
            .onReceive(self.navigationCoordinator.$pendingRequest.receive(on: RunLoop.main)) { _ in self.consumeRoute() }
            .onReceive(NotificationCenter.default.publisher(for: .libraryDidChange).receive(on: RunLoop.main)) { _ in
                self.viewModel.onLibraryChanged()
            }
            .onReceive(NotificationCenter.default.publisher(for: .translationCacheUpdated).receive(on: RunLoop.main)) { notification in
                self.viewModel.onTranslationCacheUpdated(for: notification.userInfo?["quoteID"] as? UUID)
            }
            .onChange(of: self.state.currentQuoteID) { _, _ in self.pendingDeleteID = nil }
            .task(id: self.state.currentQuoteID) {
                if self.passageID == nil { self.featureDiscoveryController.updateHomeQuoteReady(self.state.currentQuoteID != nil) }
            }
    }

    @ViewBuilder
    private var page: some View {
        if let message = self.state.errorMessage {
            ContentUnavailableView {
                Label("Could not open passage", systemImage: "book.closed")
            } description: { Text(message) } actions: {
                Button("Try again") {
                    if let passageID {
                        self.viewModel.showQuote(withID: passageID)
                    } else {
                        self.viewModel.onAppear()
                    }
                }
                if self.passageID == nil, self.state.currentCollection != .all, self.state.currentQuoteID == nil {
                    Button("Read all collections") { self.viewModel.onCollectionChanged(.all) }
                }
            }
        } else if self.state.currentQuoteID == nil {
            ProgressView("Opening passage")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            self.byline
                            if self.state.isTemporaryScript {
                                Button("Temporary script · Use default", action: self.viewModel.useDefaultScript)
                                    .frame(minHeight: 44).padding(.horizontal, DesignTokens.Spacing.xl)
                            }
                            if self.state.evidenceUnavailable {
                                Button("Retry translation evidence", action: self.viewModel.onLibraryChanged)
                                    .frame(minHeight: 44).padding(.horizontal, DesignTokens.Spacing.xl)
                            }
                            Spacer(minLength: DesignTokens.Spacing.lg)
                            QuoteCardSectionView(state: self.state, palette: self.palette)
                                .padding(.horizontal, DesignTokens.Spacing.xl)
                            Spacer(minLength: DesignTokens.Spacing.md)
                            if self.passageID == nil {
                                RunicInlineTip(tip: HomeNextQuoteTip(), palette: self.palette, refreshID: self.featureDiscoveryController.refreshID, accessibilityIdentifier: "tip_home_next")
                                    .padding(.horizontal, DesignTokens.Spacing.xl)
                                RunicInlineTip(tip: HomeSaveQuoteTip(), palette: self.palette, refreshID: self.featureDiscoveryController.refreshID, accessibilityIdentifier: "tip_home_save")
                                    .padding(.horizontal, DesignTokens.Spacing.xl)
                            }
                            if !self.size.isAccessibilitySize, geometry.size.height > 440, self.state.runicText.count < 115 {
                                CoastEngraving(palette: self.palette)
                                    .frame(maxHeight: 200)
                            }
                        }
                        .frame(minHeight: geometry.size.height)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                    }
                    .id(self.state.currentQuoteID)
                }
                PassageActions(viewModel: self.viewModel, palette: self.palette, showShare: self.$showShare, showInspector: self.$showInspector)
                    .frame(maxWidth: 640)
            }
        }
    }

    private var byline: some View {
        let layout = self.size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout())
        return layout {
            ScriptMenu(selectedScript: Binding(get: { self.state.currentScript }, set: self.viewModel.onScriptChanged), identifier: "quote_script_selector")
            if !self.size.isAccessibilitySize { Spacer(minLength: DesignTokens.Spacing.xs) }
            Text(self.state.renderingLabel)
                .font(.footnote.weight(.medium))
                .multilineTextAlignment(self.size.isAccessibilitySize ? .leading : .trailing)
                .foregroundStyle(self.palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("quote_rendering_method")
        }
        .padding(.horizontal, DesignTokens.Spacing.xl)
    }

    private var collectionTitle: String {
        self.state.currentCollection == .all ? "Runatal" : self.state.currentCollection.displayName
    }

    private var collectionMenu: some View {
        Menu {
            Picker("Reading mode", selection: Binding(get: { self.state.currentReadingMode }, set: { mode in
                if mode == .daily { self.viewModel.refresh() } else { self.viewModel.onNextQuoteTapped() }
            })) {
                ForEach(WidgetMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.inline)
            Picker("Collection", selection: Binding(get: { self.state.currentCollection }, set: self.viewModel.onCollectionChanged)) {
                ForEach(QuoteCollection.allCases) { item in
                    Text(item.displayName).tag(item)
                }
            }
        } label: {
            HStack(spacing: DesignTokens.Spacing.xxs) {
                ViewThatFits(in: .horizontal) {
                    Text(self.collectionTitle)
                        .font(.system(.title, design: .serif, weight: .semibold))
                        .fixedSize()
                    Text(self.collectionTitle).font(.headline).fixedSize()
                    Image(systemName: self.state.currentCollection.systemImage)
                }
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
            .foregroundStyle(self.palette.textPrimary)
        }
        .accessibilityLabel("Reading collection")
        .accessibilityInputLabels([Text(self.collectionTitle), Text("Reading collection")])
        .accessibilityValue("\(self.state.currentCollection.displayName), \(self.state.currentReadingMode.displayName)")
        .accessibilityIdentifier("quote_collection_menu")
    }

    private var more: some View {
        Menu("Passage actions", systemImage: "ellipsis") {
            QuoteCopyMenu(
                runicText: self.state.runicText,
                latinText: self.state.latinText,
                author: self.state.author,
                script: self.state.currentScript,
                presentationSource: self.state.runicPresentationSource,
                evidenceTier: self.state.runicEvidenceTier,
                primarySourceLabel: self.state.runicPrimarySourceLabel,
                warnings: self.state.runicWarnings,
                isRunicRenderingAvailable: self.state.isRunicRenderingAvailable,
                passageSource: self.state.quoteSource,
                isPersonal: self.viewModel.currentQuoteRecord()?.isPersonal ?? true,
            )
            Menu("Move to collection", systemImage: "folder") {
                ForEach(QuoteCollection.allCases.filter { $0 != .all }) { collection in
                    let selected = self.viewModel.currentQuoteRecord()?.collection == collection
                    Button(collection.displayName, systemImage: selected ? "checkmark" : "folder") {
                        self.viewModel.moveCurrentQuote(to: collection)
                    }
                    .disabled(selected)
                }
            }
            Button(self.viewModel.currentQuoteRecord()?.builtInID == nil ? "Edit quote" : "Create a version", systemImage: "pencil") { self.editingQuote = self.viewModel.currentQuoteRecord() }
            Divider()
            Button("Hide in archive", systemImage: "eye.slash", action: self.viewModel.hideCurrentQuote)
            Button("Delete quote", systemImage: "trash", role: .destructive) { self.pendingDeleteID = self.state.currentQuoteID }
        }
        .accessibilityIdentifier("quote_actions_button")
    }

    private var share: some View {
        ShareQuoteView(
            runicText: self.state.runicText,
            latinText: self.state.latinText,
            author: self.state.author,
            script: self.state.currentScript,
            font: self.state.currentFont,
            presentationSource: self.state.runicPresentationSource,
            evidenceTier: self.state.runicEvidenceTier,
            primarySourceLabel: self.state.runicPrimarySourceLabel,
            warnings: self.state.runicWarnings,
            isRunicRenderingAvailable: self.state.isRunicRenderingAvailable,
            passageSource: self.state.quoteSource,
            isPersonal: self.viewModel.currentQuoteRecord()?.isPersonal ?? true,
        )
    }

    private func consumeRoute() {
        guard self.passageID == nil, self.isVisible, let request = self.navigationCoordinator.consumePendingRequest() else { return }
        self.pendingDeleteID = nil
        self.showShare = false
        self.showInspector = false
        self.viewModel.onOpenQuoteDeepLink(
            quoteID: request.id,
            scriptRaw: request.script?.rawValue,
            modeRaw: request.mode?.rawValue,
            collectionRaw: request.collection?.rawValue,
        )
    }
}
