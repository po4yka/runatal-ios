//
//  CreateEditQuoteView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

struct CreateEditQuoteView: View {
    @StateObject private var viewModel: CreateEditQuoteViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @State private var confirmDiscard = false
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
            return draft.quoteText != quote.textLatin || draft.author != quote.author ||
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
        .scrollDismissesKeyboard(.interactively)
        .background(self.palette.background)
        .navigationTitle(self.mode.navigationTitle)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar { self.editorActions }
            .interactiveDismissDisabled(self.hasChanges)
            .confirmationDialog("Discard changes?", isPresented: self.$confirmDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { self.dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .onChange(of: self.viewModel.state.showSuccess) { _, didSave in
                guard didSave else { return }
                self.focus = nil
                if case .edit = self.mode, let id = self.viewModel.state.savedQuoteID {
                    self.onSaved?(id)
                    self.dismiss()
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
                        self.confirmDiscard = true
                    } else {
                        self.dismiss()
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(self.mode.saveButtonTitle) {
                    self.viewModel.save()
                    if self.viewModel.validation.quoteTextError != nil {
                        self.focus = .text
                    } else if self.viewModel.validation.authorError != nil {
                        self.focus = .author
                    }
                }
                .disabled(self.viewModel.state.isSaving)
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            if let error = self.viewModel.state.errorMessage {
                Label("Couldn’t save the quote. \(error)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(self.palette.error)
                    .accessibilityIdentifier("quote_save_error")
            }

            self.quoteField
            self.authorField
            self.sourceField

            Picker("Collection", selection: Binding(
                get: { self.viewModel.state.collection },
                set: self.viewModel.updateCollection,
            )) {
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
            Text("Quote").font(.headline)
            TextField(
                "Enter your quote text...",
                text: Binding(get: { self.viewModel.state.quoteText }, set: self.viewModel.updateQuoteText),
                axis: .vertical,
            )
            .accessibilityLabel("Quote")
            .focused(self.$focus, equals: .text)
            .lineLimit(3 ... 8)
            .font(.system(.title2, design: .serif))

            HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
                if let error = self.viewModel.validation.quoteTextError {
                    self.validationMessage(error)
                }
                Spacer(minLength: 0)
                Text("\(self.viewModel.state.quoteText.count) / \(AppConstants.maxQuoteLength)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(self.palette.textSecondary)
            }
            Divider()
        }
    }

    private var authorField: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Author").font(.headline)
            TextField("Required", text: Binding(get: { self.viewModel.state.author }, set: self.viewModel.updateAuthor))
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
            Text("Source").font(.headline)
            TextField("Optional", text: Binding(get: { self.viewModel.state.source }, set: self.viewModel.updateSource), axis: .vertical)
                .focused(self.$focus, equals: .source)
                .lineLimit(1 ... 4)
                .frame(minHeight: 44)
            Divider()
        }
    }

    private func validationMessage(_ message: String) -> some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(self.palette.error)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text("Elder Futhark transliteration")
                .font(.subheadline)
                .foregroundStyle(self.palette.textSecondary)
            Text(self.viewModel.state.runicPreview)
                .runicTextStyle(script: .elder, font: .noto, style: .title2)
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
                    Text("View Quote").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(self.palette.background)
                .tint(self.palette.accent)
                .controlSize(.large)
            }
            Button("Create another") {
                self.viewModel.resetForNewQuote()
                self.focus = .text
            }
            .frame(maxWidth: .infinity)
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
