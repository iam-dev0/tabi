import Foundation
import UserNotifications

/// Manages local renewal reminders using `UNUserNotifications`.
///
/// Reminders are scheduled per-subscription. Each subscription's reminder is
/// fired at 9:00am local time on `nextRenewalDate - reminderOffsetDays`, as long
/// as the subscription is active (`!isArchived`), has reminders enabled, and the
/// computed fire date is in the future. Notification identifiers are deterministic
/// (`"renewal-<uuid>"`) so a reschedule simply replaces the previous request.
@MainActor
final class NotificationService {
    static let shared = NotificationService()

    private let center = UNUserNotificationCenter.current()

    /// Hour of day (local) at which renewal reminders fire.
    private let reminderHour = 9

    private init() {}

    // MARK: - Authorization

    /// Requests alert/sound/badge authorization. Returns `true` if granted.
    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Current authorization status (useful for settings UI).
    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    // MARK: - Scheduling

    /// Cancels any existing reminder for `sub`, then schedules a fresh one when
    /// eligible: reminders enabled, not archived, and the fire date is in the future.
    func reschedule(for sub: Subscription, currency: CurrencyService = .shared) {
        let id = identifier(for: sub)
        center.removePendingNotificationRequests(withIdentifiers: [id])

        guard sub.reminderEnabled, !sub.isArchived else { return }

        let calendar = Calendar.current

        // For an active trial, remind before the trial ends; otherwise before the
        // next renewal. Fire date = (target - offset days) at the reminder hour.
        let targetDate = sub.isActiveTrial ? sub.trialEndDate : sub.nextRenewalDate
        let offsetDays = sub.isActiveTrial ? sub.trialReminderOffsetDays : sub.reminderOffsetDays
        let targetDay = calendar.startOfDay(for: targetDate)
        guard let offsetDay = calendar.date(byAdding: .day,
                                            value: -max(0, offsetDays),
                                            to: targetDay) else { return }

        var fireComponents = calendar.dateComponents([.year, .month, .day], from: offsetDay)
        fireComponents.hour = reminderHour
        fireComponents.minute = 0

        guard let fireDate = calendar.date(from: fireComponents), fireDate > Date() else { return }

        let content = makeContent(for: sub, currency: currency)

        let triggerComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute],
                                                        from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: triggerComponents, repeats: false)

        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }

    /// Removes the pending reminder for `sub`.
    func cancel(for sub: Subscription) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier(for: sub)])
    }

    /// Reschedules reminders for an entire collection (e.g. after import or sync).
    func rescheduleAll(_ subs: [Subscription], currency: CurrencyService = .shared) {
        for sub in subs {
            reschedule(for: sub, currency: currency)
        }
    }

    /// Removes every pending renewal reminder this app has scheduled.
    func cancelAll() {
        center.removeAllPendingNotificationRequests()
    }

    // MARK: - Content

    private func makeContent(for sub: Subscription, currency: CurrencyService) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()

        let name = sub.name.isEmpty ? "Subscription" : sub.name
        let targetDate = sub.isActiveTrial ? sub.trialEndDate : sub.nextRenewalDate
        let whenText = relativeWhenText(to: targetDate)

        if sub.isActiveTrial {
            content.title = "\(name) trial ends \(whenText)"
            if sub.afterTrialBehavior == .renews {
                let priceText = currency.format(sub.priceAfterTrial, currencyCode: sub.currencyCode)
                content.body = "It converts to \(priceText) on \(Self.dateFormatter.string(from: targetDate)). Cancel before then to avoid the charge."
            } else {
                content.body = "Your free trial ends on \(Self.dateFormatter.string(from: targetDate))."
            }
        } else {
            content.title = "\(name) renews \(whenText)"
            let priceText = currency.format(sub.price, currencyCode: sub.currencyCode)
            content.body = "\(priceText) will be charged on \(Self.dateFormatter.string(from: targetDate))."
        }

        content.sound = .default
        content.threadIdentifier = "renewals"
        content.userInfo = ["subscriptionID": sub.id.uuidString]

        return content
    }

    /// Human-friendly "when" phrasing relative to today for the title.
    private func relativeWhenText(to date: Date) -> String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let targetDay = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: today, to: targetDay).day ?? 0

        switch days {
        case ..<0: return "soon"
        case 0:    return "today"
        case 1:    return "tomorrow"
        default:   return "in \(days) days"
        }
    }

    // MARK: - Helpers

    private func identifier(for sub: Subscription) -> String {
        "renewal-\(sub.id.uuidString)"
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}
