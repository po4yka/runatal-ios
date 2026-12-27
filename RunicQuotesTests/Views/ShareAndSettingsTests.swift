//
//  ShareAndSettingsTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

#if os(iOS)
    import Photos
    @testable import RunicQuotes
    import SwiftUI
    import Testing
    import UIKit

    @Suite(.serialized, .tags(.viewModel))
    @MainActor
    struct ShareAndSettingsTests {
        @Test
        func deniedPhotoAccessShowsRecoveryWithoutClaimingSuccess() async throws {
            var requested = false
            let saver = PhotoLibraryImageSaver(requestAuthorization: {
                requested = true
                return .denied
            }, writeImage: { _ in Issue.record("Denied access must stop the write") })
            let host = await CoverageHost(ShareQuoteView(
                runicText: "ᚠᚢᚦ", latinText: "Futh", author: "Reader", script: .elder, font: .noto, imageSaver: saver,
            ).dynamicTypeSize(.accessibility2))
            defer { host.close() }
            try #require(await host.shows("Save to Photos"))
            #expect(!requested)
            try #require(host.tap("Save to Photos"))
            #expect(await TestSupport.eventually { host.alert?.title == "Could not save the image" })
            #expect(host.alert?.message == PhotoLibraryImageSaveError.accessDenied.localizedDescription)
            #expect(requested)
            #expect(!host.contains("Saved to Photos"))
        }

        @Test
        func unrenderableCardOffersTextSharingWithoutPhotoActions() async throws {
            let host = await CoverageHost(ShareQuoteView(
                runicText: "", latinText: "Futh", author: "Reader", script: .elder, font: .noto,
                presentationSource: .savedHistoricalArtifact, evidenceTier: .unsupported, primarySourceLabel: "Historical reading",
                warnings: ["No glyphs"], isRunicRenderingAvailable: false,
            ).environment(\.displayScale, 0.25))
            defer { host.close() }
            try #require(await host.shows("Share text"))
            #expect(!host.contains("Save to Photos"))
            try #require(host.tap("Share text"))
            #expect(await TestSupport.eventually { host.presented != nil })
        }

        @Test
        func cardKeepsSourceAndWarningsInTheRenderedImage() throws {
            let base = ShareCardContent(
                runicText: "", latinText: "Futh", author: "Reader", script: .elder, font: .noto, isRunicRenderingAvailable: false,
                style: .light, presentationSource: .savedHistoricalArtifact, evidenceTier: .unsupported, primarySourceLabel: "Historical reading",
            )
            var annotated = base
            annotated.warnings = ["No glyphs", "Read the original text"]
            let plain = try #require(base.exportImage(displayScale: 1))
            let image = try #require(annotated.exportImage(displayScale: 1))
            #expect(plain.size.width == image.size.width)
            #expect(image.size.height > plain.size.height)
        }

        private func settings(repository: TestPreferencesRepository, discovery: FeatureDiscoveryController) async -> CoverageHost {
            let reminder = DailyReminderViewModel(client: SystemDailyReminderClient(), preferencesRepository: repository, canManageReminders: false)
            return await CoverageHost(
                SettingsView(viewModel: SettingsViewModel(preferencesRepository: repository))
                    .environmentObject(reminder)
                    .environmentObject(discovery)
                    .environment(\.userPreferencesRepository, repository),
            )
        }

        @Test
        func settingsDoNotExposeTheFailingStorePath() async throws {
            let preferences = TestPreferencesRepository()
            preferences.snapshotResult = .failure(TestError(message: "/private/documents/reading"))
            let host = await self.settings(repository: preferences, discovery: FeatureDiscoveryController())
            defer { host.close() }
            try #require(await TestSupport.eventually { host.alert?.title == "Settings error" })
            let message = try #require(host.alert?.message)
            #expect(!message.contains("private"))
            #expect(message.contains("Failed to load preferences"))
        }

        @Test
        func tipsResetFailureDoesNotPromiseFreshTips() async throws {
            let discovery = FeatureDiscoveryController(resetDatastore: { throw TestError(message: "Reset failed") })
            let original = discovery.refreshID
            var message: String?
            let host = await CoverageHost(SettingsAboutSectionView(palette: .themed(.obsidian, for: .light)) {
                message = SettingsView.replayTips(using: discovery)
            })
            defer { host.close() }
            try #require(await host.shows("Show tips again"))
            try #require(host.tap("Show tips again"))
            #expect(message == "Could not reset tips. Try again later.")
            #expect(discovery.refreshID == original)
        }
    }
#endif
