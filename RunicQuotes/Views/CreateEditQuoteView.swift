//
//  CreateEditQuoteView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Accessibility
import SwiftUI

struct CreateEditQuoteView: View {
    @StateObject private var viewModel: CreateEditQuoteViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @State private var confirmReplacement = false
    @State private var confirmDiscard = false
    @State private var scrollPosition = ScrollPosition()
    @FocusState private var focus: Field?

    private enum Field { case text, author, source }

    private let mode: CreateEditMode
    private let onSaved: ((UUID) -> Void)?

    init(
        viewModel: CreateEditQuoteViewModel,
        mode: CreateEditMode = .create,
        onSaved: ((UUID) -> Void)? = nil,
    ) {
        self.mode = mode
        self.onSaved = onSaved
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    private var hasChanges: Bool {
        let draft = self.viewModel.state
        guard !draft.showSuccess else { return false }
        switch self.mode {
        case .create:
            return !draft.quoteText.isEmpty || !draft.author.isEmpty || !draft.source.isEmpty || draft.collection != .motivation
        case .edit(let quote):
            return draft.quoteText != quote.textLatin || draft.author != (self.mode.isAdaptation ? "" : quote.author) ||
                draft.source != (quote.source ?? "") || draft.collection != quote.collection
        }
    }

    var body: some View {
        ScrollView {
            if self.viewModel.state.showSuccess, case .create = self.mode {
                self.success
            } else {
                self.form
            }
        }
        .scrollPosition(self.$scrollPosition)
        .scrollDismissesKeyboard(.interactively)
        .background(self.palette.background)
        .navigationTitle(self.mode.navigationTitle)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if self.focus != nil {
                    HStack {
                        Spacer()
                        Button { self.focus = nil } label: {
                            Label("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down")
                                .labelStyle(.iconOnly)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("editor_dismiss_keyboard")
                    }
                    .padding(.horizontal, DesignTokens.Spacing.md)
                    .background(.bar)
                }
            }
        #endif
            .toolbar { self.editorActions }
            .interactiveDismissDisabled(self.hasChanges)
            .confirmationDialog("Discard changes?", isPresented: self.$confirmDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { self.dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .confirmationDialog("Replace saved reading?", isPresented: self.$confirmReplacement, titleVisibility: .visible) {
                Button("Save a copy") { self.viewModel.save(asCopy: true) }
                Button("Replace reading", role: .destructive) { self.viewModel.save() }
                Button("Keep editing", role: .cancel) {}
            }
            .onChange(of: self.viewModel.state.showSuccess) { _, didSave in
                guard didSave else { return }
                self.focus = nil
                if case .edit = self.mode, let id = self.viewModel.state.savedQuoteID {
                    self.onSaved?(id)
                    self.dismiss()
                } else {
                    self.scrollPosition.scrollTo(edge: .top)
                    AccessibilityNotification.Announcement("Quote added to \(self.viewModel.state.collection.displayName)").post()
                }
            }
    }

    @ToolbarContentBuilder
    private var editorActions: some ToolbarContent {
        if self.viewModel.state.showSuccess {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { self.dismiss() }
            }
        } else {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if self.hasChanges {
                        self.focus = nil
                        self.confirmDiscard = true
                    } else {
                        self.dismiss()
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(self.mode.saveButtonTitle, action: self.save)
                    .disabled(self.viewModel.state.isSaving)
            }
        }
    }

    private func save() {
        if self.viewModel.replacesReading, self.viewModel.validate() {
            self.focus = nil
            self.confirmReplacement = true
            return
        }
        self.viewModel.save()
        let validation = self.viewModel.validation
        if let message = validation.quoteTextError {
            self.focus = .text
            AccessibilityNotification.Announcement(message).post()
        } else if let message = validation.authorError {
            self.focus = .author
            AccessibilityNotification.Announcement(message).post()
        } else if let error = self.viewModel.state.errorMessage {
            self.focus = nil
            self.scrollPosition.scrollTo(edge: .top)
            AccessibilityNotification.Announcement("Couldn’t save the quote. \(error)").post()
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            if let error = self.viewModel.state.errorMessage {
                Label("Couldn’t save the quote. \(error)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(self.palette.error)
                    .accessibilityIdentifier("quote_save_error")
            }

            if self.viewModel.state.hasConflict {
                Button("Save a copy") { self.viewModel.save(asCopy: true) }.frame(minHeight: 44)
            }
            if case .edit(let quote) = self.mode, quote.builtInID != nil {
                Text("Your copy will credit \(quote.author) as the original source. Add your name to sign the adaptation.")
                    .foregroundStyle(self.palette.textSecondary)
            } else if self.viewModel.replacesReading {
                Text("Changing the text replaces the saved runes and removes their translation sources. Save a copy to keep both versions.")
                    .foregroundStyle(self.palette.textSecondary)
            }
            self.quoteField
            self.authorField
            self.sourceField

            Picker("Collection", selection: Binding(
                get: { self.viewModel.state.collection },
                set: self.viewModel.updateCollection,
            )) {
                // Older rows can contain the library filter. Require a real collection on save.
                if self.viewModel.state.collection == .all {
                    Text(QuoteCollection.all.displayName).tag(QuoteCollection.all).disabled(true)
                }
                ForEach(QuoteCollection.allCases.filter { $0 != .all }) { collection in
                    Text(collection.displayName).tag(collection)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("editor_collection")
            if let error = self.viewModel.validation.collectionError {
                self.validationMessage(error)
            }

            if !self.viewModel.state.runicPreview.isEmpty || !self.viewModel.state.transliterationWarnings.isEmpty {
                Divider()
                self.preview
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .textFieldStyle(.plain)
        .foregroundStyle(self.palette.textPrimary)
        .tint(self.palette.accent)
    }

    private var quoteField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Quote").font(.headline).accessibilityHidden(true)
            TextField(
                "Enter your quote text...",
                text: Binding(get: { self.viewModel.state.quoteText }, set: self.viewModel.updateQuoteText),
                prompt: Text("Enter your quote text...").foregroundStyle(self.palette.textSecondary),
                axis: .vertical,
            )
            .accessibilityLabel("Quote, required")
            .focused(self.$focus, equals: .text)
            .lineLimit(3 ... 8)
            .font(.system(.title2, design: .serif))

            if let error = self.viewModel.validation.quoteTextError {
                self.validationMessage(error)
            }
            let count = self.viewModel.state.quoteText.count
            Text("\(count) / \(AppConstants.maxQuoteLength)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(self.palette.textSecondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("\(count) of \(AppConstants.maxQuoteLength) characters")
            Divider()
        }
    }

    private var authorField: some View {
        let adaptation = self.mode.isAdaptation
        return VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text(adaptation ? "Adapted by" : "Author").font(.headline).accessibilityHidden(true)
            TextField("Required", text: Binding(get: { self.viewModel.state.author }, set: self.viewModel.updateAuthor), prompt: Text(adaptation ? "Optional" : "Required").foregroundStyle(self.palette.textSecondary))
                .accessibilityIdentifier("Required")
                .accessibilityLabel(adaptation ? "Adapted by, optional" : "Author, required")
                .focused(self.$focus, equals: .author)
                .submitLabel(.next)
                .onSubmit { self.focus = .source }
                .frame(minHeight: 44)
            if let error = self.viewModel.validation.authorError {
                self.validationMessage(error)
            }
            Divider()
        }
    }

    private var sourceField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Source").font(.headline).accessibilityHidden(true)
            TextField("Optional", text: Binding(get: { self.viewModel.state.source }, set: self.viewModel.updateSource), prompt: Text("Optional").foregroundStyle(self.palette.textSecondary), axis: .vertical)
                .accessibilityLabel("Source, optional")
                .focused(self.$focus, equals: .source)
                .lineLimit(1 ... 4)
                .frame(minHeight: 44)
            Divider()
        }
    }

    private func validationMessage(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.circle")
            .accessibilityLabel(message)
            .font(.subheadline)
            .foregroundStyle(self.palette.error)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            let script = self.viewModel.state.previewScript
            Text(self.viewModel.state.showsSavedReading ? "Saved reading · \(script.displayName)" : "Transliteration · \(script.displayName)")
                .font(.subheadline)
                .foregroundStyle(self.palette.textSecondary)
            Text(self.viewModel.state.runicPreview)
                .runicTextStyle(script: script, font: RunicFontConfiguration.recommendedFont(for: script), style: .title2)
                .accessibilityLabel(RuneInfo.spokenReading(self.viewModel.state.runicPreview, script: script))
                .foregroundStyle(self.palette.runeText)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(self.viewModel.state.transliterationWarnings, id: \.self) { warning in
                Label(warning, systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(self.palette.textSecondary)
            }
        }
    }

    private var success: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xl) {
            Label("Added to \(self.viewModel.state.collection.displayName)", systemImage: "checkmark")
                .font(.headline)
                .foregroundStyle(self.palette.accent)

            if let id = self.viewModel.state.savedQuoteID, let onSaved {
                Button {
                    onSaved(id)
                    self.dismiss()
                } label: {
                    Text("View Quote")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(self.palette.background)
                .tint(self.palette.accent)
                .controlSize(.large)
            }
            Button {
                self.viewModel.resetForNewQuote()
                self.focus = .text
            } label: {
                Text("Create another")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
            }
            Divider()
            QuoteListRow(palette: self.palette, quoteText: self.viewModel.state.quoteText, author: self.viewModel.state.author)
        }
        .padding(DesignTokens.Spacing.lg)
    }
}

#Preview("Create") {
    NavigationStack { CreateEditQuoteView(viewModel: .preview()) }
}

#Preview("Edit") {
    let record = QuoteRecord(from: Quote(textLatin: "Not all those who wander are lost.", author: "J.R.R. Tolkien", collection: .tolkien))
    NavigationStack {
        CreateEditQuoteView(viewModel: .preview(mode: .edit(record)), mode: .edit(record))
    }
}
