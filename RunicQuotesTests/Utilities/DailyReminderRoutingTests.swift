//
//  DailyReminderRoutingTests.swift
//  RunicQuotes
//
//  Created by Claude on 27.12.26.
//

@testable import RunicQuotes
import Testing
import UserNotifications

@Suite(.tags(.utility))
struct DailyReminderRoutingTests {
    @Test
    func onlyOpeningTheScheduledDailyReminderRoutesToReading() throws {
        let request = try SystemDailyReminderClient.request(at: DailyReminderTime(hour: 8, minute: 0))
        let open = UNNotificationDefaultActionIdentifier
        #expect(DailyReminderNotificationDelegate.opensDailyReading(action: open, request: request))
        for action in [UNNotificationDismissActionIdentifier, "unrelated-action"] {
            #expect(!DailyReminderNotificationDelegate.opensDailyReading(action: action, request: request))
        }

        let other = UNNotificationRequest(identifier: "other", content: request.content, trigger: nil)
        #expect(!DailyReminderNotificationDelegate.opensDailyReading(action: open, request: other))
        for route in [nil, "other", "Daily"] {
            let content = UNMutableNotificationContent()
            content.userInfo["route"] = route
            let invalid = UNNotificationRequest(identifier: request.identifier, content: content, trigger: nil)
            #expect(!DailyReminderNotificationDelegate.opensDailyReading(action: open, request: invalid))
        }
    }

    @Test
    func firstGrantCanRecoverFromAnUnavailableNotificationClient() async throws {
        var attempts = 0
        try await SystemDailyReminderClient.submit(afterFirstGrant: true) { true } add: {
            attempts += 1
            if attempts == 1 { throw TestError(message: "Client not ready") }
        }
        #expect(attempts == 2)
    }

    @Test(arguments: [false, true])
    func retryStopsAfterOneFailureOrWhenAuthorizationOrRequestChanges(stillCurrent: Bool) async {
        var attempts = 0
        let original = TestError(message: "Client not ready")
        let persistent = TestError(message: "Unable to schedule")
        await #expect(throws: stillCurrent ? persistent : original) {
            try await SystemDailyReminderClient.submit(afterFirstGrant: true) { stillCurrent } add: {
                attempts += 1
                throw attempts == 1 ? original : persistent
            }
        }
        #expect(attempts == (stillCurrent ? 2 : 1))
    }

    @Test
    func cancellationAndExistingAuthorizationNeverRetry() async {
        var attempts = 0
        let failure = TestError(message: "Unable to schedule")
        await #expect(throws: failure) {
            try await SystemDailyReminderClient.submit(afterFirstGrant: false) { true } add: {
                attempts += 1
                throw failure
            }
        }
        #expect(attempts == 1)
        await #expect(throws: CancellationError.self) {
            try await SystemDailyReminderClient.submit(afterFirstGrant: true) { true } add: {
                attempts += 1
                throw CancellationError()
            }
        }
        #expect(attempts == 2)
    }
}

@MainActor
extension DailyReminderRoutingTests {
    @Test
    func responsesCompleteImmediatelyAndOnlyAnOwnedOpenQueuesNavigation() async throws {
        var events: [String] = []
        let delegate = DailyReminderNotificationDelegate { events.append("open") }
        let request = SystemDailyReminderClient.request(at: .morning)
        delegate.receive(action: UNNotificationDismissActionIdentifier, request: request) { events.append("dismissed") }
        delegate.receive(action: UNNotificationDefaultActionIdentifier, request: request) { events.append("completed") }
        #expect(events == ["dismissed", "completed"])
        try #require(await TestSupport.eventually { events.count == 3 })
        #expect(events == ["dismissed", "completed", "open"])
    }

    @Test(arguments: [UNAuthorizationStatus.authorized, .provisional, .denied])
    func retryRechecksTheCurrentNotificationPermission(status: UNAuthorizationStatus) async throws {
        let recorder = ReminderSubmissionRecorder(statusAfterGrant: status)
        let client = SystemDailyReminderClient(center: recorder.center)
        try #require(try await client.requestPermission())
        if status == .denied {
            await #expect(throws: ReminderSubmissionRecorder.failure) { try await client.schedule(at: .morning) }
            #expect(recorder.attempts == 1)
        } else {
            try await client.schedule(at: .morning)
            #expect(recorder.attempts == 2)
        }
        #expect(recorder.statusReads == 2)
    }

    @Test
    func cancelDuringSubmissionInvalidatesTheOriginalRetry() async throws {
        let (gate, release) = AsyncStream<Void>.makeStream()
        let recorder = ReminderSubmissionRecorder(statusAfterGrant: .authorized, gate: gate)
        let client = SystemDailyReminderClient(center: recorder.center)
        try #require(try await client.requestPermission())
        let schedule = Task { try await client.schedule(at: .morning) }
        defer { release.finish() }
        try #require(await TestSupport.eventually { recorder.attempts == 1 })
        await client.cancel()
        release.finish()
        await #expect(throws: ReminderSubmissionRecorder.failure) { try await schedule.value }
        #expect(recorder.attempts == 1)
        #expect(recorder.statusReads == 2)
    }
}

@MainActor
private final class ReminderSubmissionRecorder {
    static let failure = TestError(message: "Local notification client is not ready")
    private let statusAfterGrant: UNAuthorizationStatus
    private let gate: AsyncStream<Void>?
    private(set) var attempts = 0
    private(set) var statusReads = 0

    init(statusAfterGrant: UNAuthorizationStatus, gate: AsyncStream<Void>? = nil) {
        self.statusAfterGrant = statusAfterGrant
        self.gate = gate
    }

    var center: SystemDailyReminderClient.Center {
        .init(
            authorizationStatus: { await self.status() },
            requestAuthorization: { options in
                #expect(options == [.alert, .sound])
                return true
            },
            add: { request in
                #expect(request.identifier == SystemDailyReminderClient.requestIdentifier)
                try await self.submit()
            },
            remove: { identifiers in
                #expect(identifiers == [SystemDailyReminderClient.requestIdentifier])
            },
        )
    }

    private func status() -> UNAuthorizationStatus {
        self.statusReads += 1
        return self.statusReads == 1 ? .notDetermined : self.statusAfterGrant
    }

    private func submit() async throws {
        self.attempts += 1
        guard self.attempts == 1 else { return }
        if let gate {
            for await _ in gate {}
        }
        throw Self.failure
    }
}
