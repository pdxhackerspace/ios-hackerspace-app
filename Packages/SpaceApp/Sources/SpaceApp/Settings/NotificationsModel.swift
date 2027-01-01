import Observation
import SpaceCore
import SpaceServices
import UIKit
import UserNotifications

/// What the member wants to hear about, and the notifications waiting to be shown.
@MainActor @Observable
public final class NotificationsModel {
    private struct Saved: Codable {
        var enabled: Set<NotificationCategory> = []
        var reminders = EventReminders()
        var prints = PrintWatch()
        var announcements = AnnouncementWatch()
    }

    private static let key = "notifications"
    private var saved: Saved { didSet { save() } }
    /// The member said no in the system prompt, or turned notifications off in the Settings app.
    private(set) var isBlocked = false
    /// Categories this person's features can supply.
    var available: Set<NotificationCategory> = []

    init() {
        saved = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    var enabled: Set<NotificationCategory> { saved.enabled }
    var reminders: EventReminders { saved.reminders }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: Self.key)
    }

    // MARK: Choices

    /// Choices waiting for the system's answer. Their switches stay on meanwhile, so a tap never looks ignored.
    /// Each holds the latest request, so an answer to an earlier tap cannot decide a later one.
    private var waitingCategories: [NotificationCategory: UUID] = [:]
    private var waitingReminders: [EventItem.ID: UUID] = [:]

    func isOn(_ category: NotificationCategory) -> Bool {
        enabled.contains(category) || waitingCategories[category] != nil
    }

    func hasReminder(for event: EventItem) -> Bool {
        reminders.includes(event.id) || waitingReminders[event.id] != nil
    }

    func set(_ category: NotificationCategory, on: Bool) async {
        if on {
            let request = UUID()
            waitingCategories[category] = request
            let allowed = await askSystem()
            // Nothing is left to do if the member changed it again while the question was open.
            guard waitingCategories[category] == request else { return }
            waitingCategories[category] = nil
            guard allowed else { return }
            saved.enabled.insert(category)
        } else {
            waitingCategories[category] = nil
            saved.enabled.remove(category)
            // Start fresh next time, so turning it back on does not send old news.
            switch category {
            case .events:
                waitingReminders = [:]
                saved.reminders.saved.keys.forEach(removeScheduled)
                saved.reminders = EventReminders()
            case .prints: saved.prints = PrintWatch()
            case .announcements: saved.announcements = AnnouncementWatch()
            }
        }
    }

    func turnEverythingOff() async {
        for category in NotificationCategory.allCases { await set(category, on: false) }
    }

    func setReminder(_ on: Bool, for event: EventItem) async {
        guard on else {
            waitingReminders[event.id] = nil
            saved.reminders.remove(event.id)
            removeScheduled(event.id)
            return
        }
        let request = UUID()
        waitingReminders[event.id] = request
        let allowed = await askSystem()
        guard waitingReminders[event.id] == request else { return }
        waitingReminders[event.id] = nil
        guard allowed else { return }
        saved.enabled.insert(.events)
        saved.reminders.add(event)
        await didLoad(events: [event])
    }

    /// Everything tied to a member goes. Reminders for events stay with the device's owner only
    /// while they are signed in, so they go too.
    func forgetMember() {
        waitingCategories = [:]
        waitingReminders = [:]
        saved = Saved()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    func checkSystemSetting() async {
        isBlocked = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    private func askSystem() async -> Bool {
        if await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized {
            isBlocked = false
            return true
        }
        let allowed = await (try? UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]))
        isBlocked = allowed != true
        return allowed == true
    }

    // MARK: News from features

    func didLoad(events: [EventItem]) async {
        guard enabled.contains(.events) else { return }
        await show(saved.reminders.reconcile(with: events, now: Date(), text: DateText()))
    }

    func didLoad(jobs: [PrintJob]) async {
        guard enabled.contains(.prints) else { return }
        await show(saved.prints.update(with: jobs))
    }

    func didLoad(announcements: [Announcement]) async {
        guard enabled.contains(.announcements) else { return }
        await show(saved.announcements.update(with: announcements))
    }

    private func show(_ planned: [PlannedNotification]) async {
        for item in planned {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.userInfo = ["path": item.destination.path]
            let trigger = item.fireAt.map {
                UNCalendarNotificationTrigger(
                    dateMatching: Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute, .second, .timeZone], from: $0
                    ),
                    repeats: false
                )
            }
            try? await UNUserNotificationCenter.current()
                .add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
    }

    private func removeScheduled(_ eventID: Int) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [EventReminders.notificationID(eventID)])
    }
}
