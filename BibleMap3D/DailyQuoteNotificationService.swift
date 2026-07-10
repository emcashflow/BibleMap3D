//
//  DailyQuoteNotificationService.swift
//  BibleMap3D
//
//  Schedules one inspirational Bible notification per day.
//

import Foundation
import UserNotifications

@MainActor
final class DailyQuoteNotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = DailyQuoteNotificationService()

    private let center = UNUserNotificationCenter.current()
    private let preferences = DailyInspirationPreferences.shared
    private let scheduleHorizonDays = 14
    private let notificationCategoryID = "DAILY_INSPIRATION"

    private override init() {
        super.init()
        center.delegate = self
    }

    func configureOnLaunch() async {
        registerCategories()
        guard preferences.isEnabled else { return }
        await refreshSchedule()
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestPermission() async -> Bool {
        preferences.hasPromptedForPermission = true
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            return granted
        } catch {
            return false
        }
    }

    func setEnabled(_ enabled: Bool) async -> Bool {
        if enabled {
            let status = await authorizationStatus()
            if status == .notDetermined {
                let granted = await requestPermission()
                guard granted else { return false }
            } else if status == .denied {
                return false
            }
            preferences.isEnabled = true
            await refreshSchedule()
            return true
        }

        preferences.isEnabled = false
        await cancelAll()
        return true
    }

    func refreshSchedule() async {
        guard preferences.isEnabled else {
            await cancelAll()
            return
        }

        await cancelAll()

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        for offset in 0..<scheduleHorizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let quote = DailyQuoteStore.quote(for: day, calendar: calendar) else {
                continue
            }

            var components = calendar.dateComponents([.year, .month, .day], from: day)
            components.hour = preferences.hour
            components.minute = preferences.minute

            let content = UNMutableNotificationContent()
            content.title = quote.citation
            content.subtitle = "Daily Inspiration"
            content.body = trimmedBody(quote.text)
            content.sound = .default
            content.categoryIdentifier = notificationCategoryID
            content.userInfo = [
                "book": quote.book,
                "chapter": quote.chapter,
                "verse": quote.verse
            ]

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: notificationIdentifier(for: day, calendar: calendar),
                content: content,
                trigger: trigger
            )

            try? await center.add(request)
        }
    }

    func cancelAll() async {
        let pending = await center.pendingNotificationRequests()
        let ids = pending
            .map(\.identifier)
            .filter { $0.hasPrefix("daily-inspiration-") }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        await MainActor.run {
            NotificationCenter.default.post(
                name: .dailyInspirationNotificationOpened,
                object: nil,
                userInfo: userInfo
            )
        }
    }

    // MARK: - Helpers

    private func registerCategories() {
        let category = UNNotificationCategory(
            identifier: notificationCategoryID,
            actions: [],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    private func notificationIdentifier(for day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        let y = parts.year ?? 0
        let m = parts.month ?? 0
        let d = parts.day ?? 0
        return "daily-inspiration-\(y)-\(m)-\(d)"
    }

    private func trimmedBody(_ text: String) -> String {
        let cleaned = text.replacingOccurrences(of: "\n", with: " ")
        if cleaned.count <= 180 { return cleaned }
        let index = cleaned.index(cleaned.startIndex, offsetBy: 177)
        return String(cleaned[..<index]) + "…"
    }
}

extension Notification.Name {
    static let dailyInspirationNotificationOpened = Notification.Name("dailyInspirationNotificationOpened")
}
