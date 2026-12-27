//
//  RuneReferenceView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import SwiftUI

struct RuneReferenceView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    @ScaledMetric(relativeTo: .footnote) private var cellWidth: CGFloat = 77
    @State private var selectedScript: RunicScript
    @Environment(\.userPreferencesRepository) private var preferences
    @State private var needsDefault: Bool
    @State private var settingsError: String?
    @State private var searchText = ""

    init(initialScript: RunicScript? = nil) {
        self._needsDefault = State(initialValue: initialScript == nil)
        self._selectedScript = State(initialValue: initialScript ?? .elder)
    }

    private var palette: AppThemePalette {
        .themed(self.runicTheme, for: self.colorScheme)
    }

    static func matchingRunes(_ searchText: String, script: RunicScript) -> [RuneInfo] {
        let catalog = RuneInfo.runes(for: script)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return catalog }
        if let match = RuneInfo.exactGlyph(query, script: script) { return [match] }
        if let number = Int(query), number > 0 {
            if script == .cirth {
                let graph = CirthGraph.erebor.first { $0.number == number }
                return catalog.filter { $0.id == graph?.id }
            }
            return number <= catalog.count ? [catalog[number - 1]] : []
        }
        return catalog.filter {
            $0.name.localizedStandardContains(query)
                || $0.meaning.localizedStandardContains(query)
                || $0.sound.localizedStandardContains(query)
                || $0.glyph.localizedStandardContains(query)
        }
    }

    var body: some View {
        if self.typeSize.isAccessibilitySize {
            self.catalog
        } else {
            self.catalog.searchable(text: self.$searchText, placement: .readingCatalog, prompt: "Name, number or glyph")
        }
    }

    private var catalog: some View {
        let matches = Self.matchingRunes(self.searchText, script: self.selectedScript)
        return ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Text("Runes")
                    .font(.system(.largeTitle, design: .serif).weight(.medium))
                    .foregroundStyle(self.palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if self.typeSize.isAccessibilitySize {
                    ReadingSearchField(text: self.$searchText, prompt: "Name, number or glyph", palette: self.palette)
                }
                self.catalogHeader
                if matches.isEmpty {
                    ContentUnavailableView {
                        Label("No matching runes", systemImage: "magnifyingglass")
                    } description: {
                        Text("Search by number, name, glyph, code point, sound or meaning.")
                    } actions: {
                        Button {
                            self.searchText = ""
                        } label: {
                            Text("Clear search")
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("rune_clear_empty_search")
                    }
                } else {
                    self.runeGrid(matches)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.bottom, DesignTokens.Spacing.xl)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task {
            guard self.needsDefault else { return }
            do {
                self.selectedScript = try self.preferences.snapshot().selectedScript
                self.needsDefault = false
            } catch { self.settingsError = error.userMessage }
        }
        .alert("Script settings", item: self.$settingsError) { _ in Button("OK", role: .cancel) {} } message: { Text($0) }
        .scrollDismissesKeyboard(.interactively)
        .background(self.palette.background.ignoresSafeArea())
        .tint(self.palette.accent)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) { ReaderSettingsButton() }
            }
    }

    private var catalogHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                self.scriptMenu.fixedSize()
                Spacer(minLength: 0)
                self.subtitle.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                self.scriptMenu
                self.subtitle
            }
        }
    }

    private var scriptMenu: some View {
        ScriptMenu(selectedScript: self.$selectedScript, identifier: "rune_script_selector") {
            self.settingsError = Self.saveDefault(self.selectedScript, in: self.preferences)
        }
    }

    static func saveDefault(_ script: RunicScript, in preferences: any UserPreferencesRepository) -> String? {
        do {
            try preferences.apply([.script(script)])
            return nil
        } catch {
            return error.userMessage
        }
    }

    private var subtitle: some View {
        Text(RuneInfo.subtitle(for: self.selectedScript))
            .font(.footnote)
            .foregroundStyle(self.palette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func runeGrid(_ matches: [RuneInfo]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: self.cellWidth), spacing: 0)], spacing: 0) {
            ForEach(matches) { rune in
                NavigationLink {
                    RuneDetailView(rune: rune)
                } label: {
                    self.runeCell(rune)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("rune_\(rune.id)")
            }
        }
    }

    private func runeCell(_ rune: RuneInfo) -> some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            Text(rune.glyph)
                .runicTextStyle(script: rune.script, font: .noto, style: .title, minSize: 32)
                .foregroundStyle(self.palette.runeText)
                .accessibilityHidden(true)
            Text(rune.name)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(self.palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, DesignTokens.Spacing.sm)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .overlay(alignment: .top) { self.palette.separator.frame(height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            rune.script == .cirth
                ? "\(rune.name), sound \(rune.sound)"
                : "\(rune.name), \(rune.meaning), sound \(rune.sound)",
        )
    }
}

#Preview {
    NavigationStack {
        RuneReferenceView()
    }
}
