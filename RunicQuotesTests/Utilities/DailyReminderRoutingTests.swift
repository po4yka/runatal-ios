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
