//
//  DailyReminderViewModelTests.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
@testable import RunicQuotes
import Testing
import UserNotifications

@MainActor
@Suite(.serialized, .tags(.viewModel))
struct DailyReminderViewModelTests {
    @Test
    func temporaryPreferencesNeverChangeScheduledReminders() async {
        let client = ReminderClientSpy()
        let repository = ReminderPreferencesSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository, canManageReminders: false)
        await model.onAppear()
        #expect(await !model.setEnabled(true))
        #expect(await !model.setEnabled(false))
        #expect(client.cancelCount == 0)
        #expect(client.scheduledTimes.isEmpty)
        #expect(!repository.value.dailyReminderEnabled)
    }

    @Test
    func enablingRequiresAcceptedRequestAndPersistedPreference() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let client = ReminderClientSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        #expect(await model.setEnabled(true))
        #expect(model.state.isEnabled)
        #expect(try repository.snapshot().dailyReminderEnabled)
        #expect(client.scheduledTimes == [.morning])
    }

    @Test
    func permissionDenialDoesNotPersistEnablement() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let client = ReminderClientSpy()
        client.permissionGranted = false
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        #expect(await !model.setEnabled(true))
        #expect(!model.state.isEnabled)
        #expect(try !repository.snapshot().dailyReminderEnabled)
        #expect(client.scheduledTimes.isEmpty)
        #expect(model.state.errorMessage != nil)
    }

    @Test
    func rejectedNativeRequestDoesNotPersistEnablement() async throws {
        let context = try TestSupport.makeModelContext()
        let repository = SwiftDataUserPreferencesRepository(modelContext: context)
        let client = ReminderClientSpy()
        client.schedulingError = TestError.failure
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        #expect(await !model.setEnabled(true))
        #expect(!model.state.isEnabled)
        #expect(try !repository.snapshot().dailyReminderEnabled)
        #expect(model.state.errorMessage != nil)
    }

    @Test
    func failedPersistenceCancelsNewReminder() async {
        let repository = ReminderPreferencesSpy()
        repository.saveError = TestError.failure
        let client = ReminderClientSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        #expect(await !model.setEnabled(true))
        #expect(!model.state.isEnabled)
        #expect(!repository.value.dailyReminderEnabled)
        #expect(client.scheduledTimes == [.morning])
        #expect(client.cancelCount == 1)
    }

    @Test
    func failedDisablePersistenceRestoresPreviousRequest() async throws {
        let repository = ReminderPreferencesSpy()
        repository.value.dailyReminderEnabled = true
        repository.value.dailyReminderTime = try DailyReminderTime(hour: 17, minute: 45)
        let client = ReminderClientSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        await model.onAppear()
        repository.saveError = TestError.failure
        #expect(await !model.setEnabled(false))
        #expect(model.state.isEnabled)
        #expect(repository.value.dailyReminderEnabled)
        #expect(client.scheduledTimes == [repository.value.dailyReminderTime, repository.value.dailyReminderTime])
        #expect(client.cancelCount == 1)
    }

    @Test
    func disabledStartupAllowsMainActorProgressWhileCancellationIsPending() async {
        let repository = ReminderPreferencesSpy()
        let client = SuspendedReminderClient()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        let startup = Task { await model.onAppear() }

        await client.waitForCancellation()
        // Reading UI state here requires the MainActor while the service is still pending.
        #expect(model.state.isWorking)
        #expect(!model.state.isEnabled)
        #expect(!repository.value.dailyReminderEnabled)
        #expect(await !model.setEnabled(true))

        await client.finishCancellation()
        await startup.value
        #expect(!model.state.isWorking)
        #expect(model.state.errorMessage == nil)
    }

    @Test
    func disablingAwaitsCancellationBeforePersistingPreference() async {
        let repository = ReminderPreferencesSpy()
        repository.value.dailyReminderEnabled = true
        let client = SuspendedReminderClient()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        await model.onAppear()
        let disable = Task { await model.setEnabled(false) }

        await client.waitForCancellation()
        #expect(model.state.isWorking)
        #expect(model.state.isEnabled)
        #expect(repository.value.dailyReminderEnabled)

        await client.finishCancellation()
        #expect(await disable.value)
        #expect(!model.state.isWorking)
        #expect(!model.state.isEnabled)
        #expect(!repository.value.dailyReminderEnabled)
    }

    @Test
    func failedDisablePersistenceWaitsForCancellationBeforeRestoringRequest() async {
        let repository = ReminderPreferencesSpy()
        repository.value.dailyReminderEnabled = true
        let client = SuspendedReminderClient()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        await model.onAppear()
        repository.saveError = TestError.failure
        let disable = Task { await model.setEnabled(false) }

        await client.waitForCancellation()
        #expect(await client.scheduledTimes == [.morning])
        #expect(model.state.errorMessage == nil)

        await client.finishCancellation()
        #expect(await !disable.value)
        #expect(await client.scheduledTimes == [.morning, .morning])
        #expect(model.state.isEnabled)
        #expect(repository.value.dailyReminderEnabled)
        #expect(model.state.errorMessage != nil)
    }

    @Test
    func nativeRequestUsesOwnedIdentifierLocalHourAndHonestReminderContent() throws {
        let time = try DailyReminderTime(hour: 17, minute: 45)
        let request = SystemDailyReminderClient.request(at: time)
        #expect(request.identifier == SystemDailyReminderClient.requestIdentifier)
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.repeats)
        #expect(trigger.dateComponents.hour == 17)
        #expect(trigger.dateComponents.minute == 45)
        #expect(request.content.title == "Daily reading reminder")
        #expect(request.content.body == "Open today’s passage in Runatal.")
        #expect(request.content.userInfo["route"] as? String == "daily")
    }

    private enum TestError: Error { case failure }
}

@MainActor
private final class ReminderClientSpy: DailyReminderClient {
    var permissionGranted = true
    var authorized = true
    var schedulingError: any Error?
    var scheduledTimes: [DailyReminderTime] = []
    var cancelCount = 0

    func requestPermission() async throws -> Bool {
        self.permissionGranted
    }

    func isAuthorized() async -> Bool {
        self.authorized
    }

    func schedule(at time: DailyReminderTime) async throws {
        if let error = self.schedulingError {
            throw error
        }
        self.scheduledTimes.append(time)
    }

    func cancel() async {
        self.cancelCount += 1
    }
}

private final class ReminderPreferencesSpy: UserPreferencesRepository, @unchecked Sendable {
    var value = UserPreferencesSnapshot()
    var saveError: any Error?
    func snapshot() throws -> UserPreferencesSnapshot {
        self.value
    }

    func apply(_ mutations: [UserPreferencesMutation]) throws -> UserPreferencesSnapshot {
        if let error = self.saveError {
            throw error
        }
        var updated = self.value
        for mutation in mutations {
            try mutation.apply(to: &updated)
        }
        self.value = updated
        return updated
    }
}

private actor SuspendedReminderClient: DailyReminderClient {
    private(set) var scheduledTimes: [DailyReminderTime] = []
    private var cancellationStarted = false
    private var cancellationContinuation: CheckedContinuation<Void, Never>?
    private var startContinuation: CheckedContinuation<Void, Never>?

    func requestPermission() async throws -> Bool {
        true
    }

    func isAuthorized() async -> Bool {
        true
    }

    func schedule(at time: DailyReminderTime) async throws {
        self.scheduledTimes.append(time)
    }

    func cancel() async {
        self.cancellationStarted = true
        self.startContinuation?.resume()
        self.startContinuation = nil
        await withCheckedContinuation { self.cancellationContinuation = $0 }
    }

    func waitForCancellation() async {
        guard !self.cancellationStarted else { return }
        await withCheckedContinuation { self.startContinuation = $0 }
    }

    func finishCancellation() {
        self.cancellationContinuation?.resume()
        self.cancellationContinuation = nil
    }
}

extension DailyReminderViewModelTests {
    @Test
    func revokedPermissionKeepsIntentVisibleUntilExplicitCancellation() async throws {
        let client = ReminderClientSpy()
        let preferences = ReminderPreferencesSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: preferences)
        #expect(await model.setEnabled(true))
        client.authorized = false
        await model.onAppear()
        #expect(model.state.isRequested && !model.state.isEnabled)
        let newTime = try DailyReminderTime(hour: 13, minute: 20)
        #expect(await model.setTime(newTime.date))
        #expect(preferences.value.dailyReminderTime == newTime)
        #expect(client.scheduledTimes == [.morning])
        #expect(preferences.value.dailyReminderEnabled)
        client.authorized = true
        await model.onAppear()
        #expect(model.state.isEnabled && model.state.isRequested)
        #expect(client.scheduledTimes.last == newTime)
        client.authorized = false
        await model.onAppear()
        #expect(await model.setEnabled(false))
        client.authorized = true
        await model.onAppear()
        #expect(!model.state.isEnabled && !model.state.isRequested)
        #expect(!preferences.value.dailyReminderEnabled)
    }
}

extension DailyReminderViewModelTests {
    @Test
    func failedRollbackCancelsTheNativeRequestAndRetryRestoresThePersistedTime() async throws {
        let repository = ReminderPreferencesSpy()
        repository.value.dailyReminderEnabled = true
        repository.value.dailyReminderTime = try DailyReminderTime(hour: 23, minute: 59)
        let client = ReminderClientSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        await model.onAppear()
        repository.saveError = TestError.failure
        client.schedulingError = TestError.failure
        #expect(await !model.setEnabled(false))
        #expect(model.state.errorMessage == DailyReminderError.reconciliationFailed.userMessage)
        #expect(model.state.isRequested)
        #expect(!model.state.isEnabled)
        #expect(!model.state.isWorking)
        #expect(repository.value.dailyReminderEnabled)
        #expect(client.cancelCount == 2)
        client.schedulingError = nil
        repository.saveError = nil
        await model.onAppear()
        #expect(model.state.isEnabled)
        #expect(model.state.errorMessage == nil)
        #expect(client.scheduledTimes == [repository.value.dailyReminderTime, repository.value.dailyReminderTime])
    }

    @Test
    func changingTimeUsesPersistedEnablementAndRestoresTheLastSuccessfulScheduleOnFailure() async throws {
        let repository = ReminderPreferencesSpy()
        let client = ReminderClientSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        let midnight = try DailyReminderTime(hour: 0, minute: 0)
        #expect(await model.setTime(midnight.date))
        #expect(!repository.value.dailyReminderEnabled)
        #expect(repository.value.dailyReminderTime == midnight)
        #expect(client.scheduledTimes.isEmpty)
        repository.value.dailyReminderEnabled = true
        let evening = try DailyReminderTime(hour: 18, minute: 45)
        #expect(await model.setTime(evening.date))
        #expect(client.scheduledTimes == [evening])
        #expect(model.state.isEnabled)
        repository.saveError = TestError.failure
        #expect(await !model.setTime(midnight.date))
        #expect(client.scheduledTimes == [evening, midnight, evening])
        #expect(model.state.isEnabled)
        #expect(model.state.time == evening)
        #expect(repository.value.dailyReminderTime == evening)
        #expect(model.state.errorMessage != nil)
    }

    @Test
    func failedPreferenceReadLeavesTheExistingRequestAlone() async throws {
        let repository = TestPreferencesRepository()
        let client = ReminderClientSpy()
        let model = DailyReminderViewModel(client: client, preferencesRepository: repository)
        #expect(await model.setEnabled(true))
        repository.snapshotResult = .failure(TestError.failure)
        let time = try DailyReminderTime(hour: 12, minute: 30)
        #expect(await !model.setTime(time.date))
        #expect(model.state.time == .morning)
        #expect(model.state.errorMessage != nil)
        #expect(client.scheduledTimes == [.morning])
        #expect(client.cancelCount == 0)
        #expect(repository.saveCalls.count == 1)
    }
}

#if os(iOS)
    extension DailyReminderViewModelTests {
        @Test
        func pausedReminderOffersSettingsInsteadOfSilentlyDisablingTheRequest() async throws {
            let client = ReminderClientSpy()
            client.authorized = false
            let preferences = ReminderPreferencesSpy()
            preferences.value.dailyReminderEnabled = true
            let model = DailyReminderViewModel(client: client, preferencesRepository: preferences)
            let host = await CoverageHost(DailyReminderView(viewModel: model))
            defer { host.close() }
            try #require(await host.shows("Open notification settings"))
            #expect(host.contains("Reminder paused. It can resume when you allow notifications. Turn it off here to cancel it."))
            #expect(model.state.errorMessage == DailyReminderError.permissionDenied.localizedDescription)
            #expect(client.scheduledTimes.isEmpty)
            #expect(preferences.value.dailyReminderEnabled)
            client.authorized = true
            await model.onAppear()
            #expect(await TestSupport.eventually { !host.contains("Open notification settings") })
            #expect(model.state.isEnabled)
            #expect(client.scheduledTimes == [.morning])
        }
    }
#endif
