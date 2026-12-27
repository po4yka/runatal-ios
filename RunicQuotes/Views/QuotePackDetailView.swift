//
//  QuotePackDetailView.swift
//  RunicQuotes
//
//  Created by Claude on 12.03.26.
//

import Accessibility
import SwiftUI

struct QuotePackDetailView: View {
    let pack: QuotePack
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.runicTheme) private var runicTheme
    let installPack: (String) async throws -> Int

    var body: some View {
        let palette = AppThemePalette.themed(self.runicTheme, for: self.colorScheme)
        ScrollView {
            QuotePackDetailContent(pack: self.pack, palette: palette, installPack: self.installPack)
        }
        .background(palette.background)
        .navigationTitle("Quote Pack")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct QuotePackDetailContent: View {
    let pack: QuotePack
    let palette: AppThemePalette
    @Environment(\.userPreferencesRepository) private var preferences
    let installPack: (String) async throws -> Int
    @State private var isInstalling = false
    @State private var installed: Bool?
    @State private var addedCount: Int?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            Text(self.pack.title)
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .foregroundStyle(self.palette.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text(self.pack.description)
                .foregroundStyle(self.palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(self.palette.error)
            }

            if self.installed == true {
                self.installedContent
            } else if self.installed == false {
                self.installContent
            } else if self.errorMessage != nil {
                Button("Try again", action: self.loadInstalledState)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            } else {
                ProgressView("Checking library")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignTokens.Spacing.lg)
        .onAppear(perform: self.loadInstalledState)
        .onReceive(NotificationCenter.default.publisher(for: .preferencesDidChange).receive(on: RunLoop.main)) { _ in
            self.loadInstalledState()
        }
        .onChange(of: self.errorMessage) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
    }

    private var installContent: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
            Button(action: self.install) {
                Label(self.pack.quoteCount == 1 ? "Install 1 quote" : "Install \(self.pack.quoteCount) quotes", systemImage: "plus")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(self.palette.background)
            .tint(self.palette.accent)
            .controlSize(.large)
            .disabled(self.isInstalling)
            .overlay(alignment: .trailing) {
                if self.isInstalling { ProgressView().padding(.trailing, DesignTokens.Spacing.sm) }
            }
            .accessibilityIdentifier("install_pack_\(self.pack.id)")

            Text("Preview")
                .font(.headline)
                .foregroundStyle(self.palette.textSecondary)
                .accessibilityAddTraits(.isHeader)

            ForEach(self.pack.quotes.prefix(4), id: \.id) { entry in
                Divider()
                QuoteListRow(palette: self.palette, quoteText: entry.textLatin, author: entry.author)
            }
        }
    }

    private var installedContent: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            Label("Installed", systemImage: "checkmark")
                .font(.headline)
                .foregroundStyle(self.palette.accent)
            if let addedCount {
                Text(addedCount == 1 ? "Added 1 quote to your library." : "Added \(addedCount) quotes to your library.")
                if addedCount < self.pack.quoteCount {
                    Text("Passages already in your library appear only once. Removed passages stay removed.").foregroundStyle(self.palette.textSecondary)
                }
            }
            NavigationLink(value: LibraryDestination.installedPack(self.pack)) {
                Label("Explore Pack", systemImage: "book")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(self.palette.background)
            .tint(self.palette.accent)
            .controlSize(.large)
            .accessibilityIdentifier("explore_pack_\(self.pack.id)")
        }
    }

    private func loadInstalledState() {
        do {
            self.installed = try self.preferences.snapshot().isPackInstalled(self.pack.id)
            if self.installed == false { self.addedCount = nil }
            self.errorMessage = nil
        } catch {
            self.installed = nil
            self.errorMessage = "Couldn’t check your library. \(error.userMessage)"
        }
    }

    private func install() {
        guard !self.isInstalling else { return }
        self.isInstalling = true
        Task {
            defer { self.isInstalling = false }
            do {
                self.addedCount = try await self.installPack(self.pack.id)
                self.installed = true
                self.errorMessage = nil
                AccessibilityNotification.Announcement("\(self.pack.title) installed").post()
            } catch {
                self.errorMessage = "Couldn’t install the pack. \(error.userMessage)"
            }
        }
    }
}

#Preview {
    NavigationStack {
        QuotePackDetailView(pack: .sample, installPack: SearchViewModel.preview().installPack)
            .environment(\.userPreferencesRepository, PreviewUserPreferencesRepository.shared)
    }
}
