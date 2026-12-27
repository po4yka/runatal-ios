//
//  FeatureDiscoveryControllerTests.swift
//  RunicQuotes
//
//  Created by Claude on 13.03.26.
//

@testable import RunicQuotes
import Testing
import TipKit

@MainActor
@Suite(.serialized, .tags(.utility))
struct FeatureDiscoveryControllerTests {
    @Test
    func ingModeReturnsLiveByDefault() {
        #expect(FeatureDiscoveryController.testingMode(for: [:]) == .live)
    }

    @Test
    func ingModeReturnsHiddenForUITesting() {
        #expect(FeatureDiscoveryController.testingMode(for: ["UI_TESTING": "1"]) == .hidden)
    }

    @Test
    func ingModePrefersShowAllOverride() {
        #expect(
            FeatureDiscoveryController.testingMode(for: [
                "UI_TESTING": "1",
                "TIPKIT_SHOW_ALL": "1",
            ]) == .showAll,
        )
    }

    @Test
    func ingModeAllowsLiveTipsDuringUITestingWhenRequested() {
        #expect(
            FeatureDiscoveryController.testingMode(for: [
                "UI_TESTING": "1",
                "TIPKIT_LIVE": "1",
            ]) == .live,
        )
    }

    @Test
    func onboardingOverrideOnlyAffectsTheRequestedTestLaunch() {
        let firstLaunch = ["UI_TESTING": "1", "SKIP_ONBOARDING": "0"]
        let returning = ["UI_TESTING": "1", "SKIP_ONBOARDING": "1"]
        #expect(!FeatureDiscoveryController.hasCompletedOnboarding(for: firstLaunch, stored: true))
        #expect(FeatureDiscoveryController.hasCompletedOnboarding(for: returning, stored: false))
        #expect(!FeatureDiscoveryController.hasCompletedOnboarding(for: ["SKIP_ONBOARDING": "1"], stored: false))
        #expect(FeatureDiscoveryController.hasCompletedOnboarding(for: [:], stored: true))
    }

    @Test
    func replayTipsUpdatesRefreshIDAndPreservesEligibilityParameters() throws {
        try self.resetTipKitState()
        defer { resetTipKitStateSilently() }

        let controller = FeatureDiscoveryController()
        controller.updateOnboardingCompleted(true)
        controller.updateHomeQuoteReady(true)

        let previousRefreshID = controller.refreshID
        try controller.replayTips()

        #expect(controller.refreshID != previousRefreshID)
        #expect(FeatureDiscoveryState.hasCompletedOnboarding)
        #expect(FeatureDiscoveryState.homeQuoteReady)
    }

    @Test
    func homeTestingSequenceAdvancesThroughNextAndSaveFlow() {
        let controller = FeatureDiscoveryController()
        controller.updateOnboardingCompleted(true)
        controller.updateHomeQuoteReady(true)

        #expect(controller.homeTestingSequence == .nextQuote)

        controller.recordHomeQuoteAdvanced()
        #expect(controller.homeTestingSequence == .saveQuote)

        controller.recordHomeQuoteSaved()
        #expect(controller.homeTestingSequence == .hidden)
    }

    @Test
    func replayTipsResetsHomeTestingSequence() throws {
        try self.resetTipKitState()
        defer { resetTipKitStateSilently() }

        let controller = FeatureDiscoveryController()
        controller.updateOnboardingCompleted(true)
        controller.updateHomeQuoteReady(true)
        controller.recordHomeQuoteAdvanced()
        controller.recordHomeQuoteSaved()

        try controller.replayTips()

        #expect(controller.homeTestingSequence == .nextQuote)
    }

    @Test
    func previewIsReadyForTheFirstReadingTip() {
        let completed = FeatureDiscoveryState.hasCompletedOnboarding
        let ready = FeatureDiscoveryState.homeQuoteReady
        defer {
            FeatureDiscoveryState.hasCompletedOnboarding = completed
            FeatureDiscoveryState.homeQuoteReady = ready
        }
        let preview = FeatureDiscoveryController.preview()
        #expect(preview.homeTestingSequence == .nextQuote)
        #expect(!preview.isUITesting)
        #expect(FeatureDiscoveryState.hasCompletedOnboarding)
        #expect(FeatureDiscoveryState.homeQuoteReady)
    }

    @Test
    func launchAttemptsConfigurationAfterAResetFailureAndCanRetry() {
        var operations: [String] = []
        let controller = FeatureDiscoveryController(
            resetDatastore: {
                operations.append("reset")
                throw TipKitError.missingGroupContainerEntitlements
            },
            configureDatastore: {
                operations.append("configure")
                if operations.count == 2 { throw TipKitError.missingGroupContainerEntitlements }
            },
        )
        let initial = controller.refreshID
        controller.prepareDatastore(reset: true)
        #expect(operations == ["reset", "configure"])
        #expect(controller.refreshID == initial)
        controller.prepareDatastore(reset: false)
        #expect(operations == ["reset", "configure", "configure"])
    }

    @Test
    func replayAcceptsAnAlreadyConfiguredStoreAndKeepsOtherFailuresVisible() throws {
        let completed = FeatureDiscoveryState.hasCompletedOnboarding
        let ready = FeatureDiscoveryState.homeQuoteReady
        defer {
            FeatureDiscoveryState.hasCompletedOnboarding = completed
            FeatureDiscoveryState.homeQuoteReady = ready
        }
        var error = TipKitError.missingGroupContainerEntitlements
        var configurations = 0
        let controller = FeatureDiscoveryController(
            resetDatastore: { throw error },
            configureDatastore: {
                configurations += 1
                if configurations == 1 { throw TipKitError.invalidPredicateValueType }
                throw TipKitError.tipsDatastoreAlreadyConfigured
            },
        )
        let initial = controller.refreshID
        #expect(throws: TipKitError.missingGroupContainerEntitlements) { try controller.replayTips() }
        #expect(configurations == 0)
        #expect(controller.refreshID == initial)
        error = .tipsDatastoreAlreadyConfigured
        #expect(throws: TipKitError.invalidPredicateValueType) { try controller.replayTips() }
        #expect(controller.refreshID == initial)
        try controller.replayTips()
        #expect(configurations == 2)
        #expect(controller.refreshID != initial)
    }

    private func resetTipKitState() throws {
        try? Tips.resetDatastore()
        UserDefaults.standard.removeObject(forKey: AppConstants.onboardingCompletedKey)
    }

    private func resetTipKitStateSilently() {
        try? Tips.resetDatastore()
        UserDefaults.standard.removeObject(forKey: AppConstants.onboardingCompletedKey)
    }
}
