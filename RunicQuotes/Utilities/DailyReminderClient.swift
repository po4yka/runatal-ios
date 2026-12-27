//
//  DailyReminderClient.swift
//  RunicQuotes
//
//  Created by Claude on 09.10.26.
//

import Foundation
import UserNotifications

protocol DailyReminderClient: Sendable {
    func requestPermission() async throws -> Bool
    func isAuthorized() async -> Bool
    func schedule(at time: DailyReminderTime) async throws
    func cancel() async
}

actor SystemDailyReminderClient: DailyReminderClient {
    nonisolated static let requestIdentifier = "runatal.daily-reading-reminder"
    private let center: UNUserNotificationCenter
    private var firstScheduleAfterGrant = false
    private var scheduleRevision = 0

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func requestPermission() async throws -> Bool {
        let firstRequest = await self.center.notificationSettings().authorizationStatus == .notDetermined
        let granted = try await self.center.requestAuthorization(options: [.alert, .sound])
        self.firstScheduleAfterGrant = firstRequest && granted
        return granted
    }

    func isAuthorized() async -> Bool {
        let settings = await self.center.notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    nonisolated static func request(at time: DailyReminderTime) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Daily reading reminder"
        content.body = "Open today’s passage in Runatal."
        content.sound = .default
        content.userInfo = ["route": "daily"]
        var components = DateComponents()
        components.calendar = .current
        components.hour = time.hour
        components.minute = time.minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        return UNNotificationRequest(identifier: self.requestIdentifier, content: content, trigger: trigger)
    }

    func schedule(at time: DailyReminderTime) async throws {
        let request = Self.request(at: time)
        let firstSchedule = self.firstScheduleAfterGrant
        self.firstScheduleAfterGrant = false
        self.scheduleRevision += 1
        let revision = self.scheduleRevision
        try await Self.submit(afterFirstGrant: firstSchedule) {
            guard await self.isAuthorized() else { return false }
            return self.scheduleRevision == revision
        } add: {
            try await self.center.add(request)
        }
    }

    /// The system can grant permission before it registers the local notification client.
    /// Retry the same request once, only while the original operation is still current.
    nonisolated(nonsending) static func submit(
        afterFirstGrant: Bool,
        canRetry: () async -> Bool,
        add: () async throws -> Void,
    ) async throws {
        do {
            try await add()
        } catch {
            guard afterFirstGrant, !(error is CancellationError) else { throw error }
            try await Task.sleep(for: .milliseconds(200))
            guard await canRetry() else { throw error }
            try Task.checkCancellation()
            try await add()
        }
    }

    func cancel() async {
        self.scheduleRevision += 1
        self.firstScheduleAfterGrant = false
        self.center.removePendingNotificationRequests(withIdentifiers: [Self.requestIdentifier])
    }
}

final class DailyReminderNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let openDaily: @MainActor @Sendable () -> Void

    init(openDaily: @escaping @MainActor @Sendable () -> Void) {
        self.openDaily = openDaily
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void,
    ) {
        let isOwnedReminder = Self.opensDailyReading(action: response.actionIdentifier, request: response.notification.request)
        completionHandler()
        guard isOwnedReminder else { return }
        Task { @MainActor in self.openDaily() }
    }

    static func opensDailyReading(action: String, request: UNNotificationRequest) -> Bool {
        action == UNNotificationDefaultActionIdentifier
            && request.identifier == SystemDailyReminderClient.requestIdentifier
            && request.content.userInfo["route"] as? String == "daily"
    }
}
