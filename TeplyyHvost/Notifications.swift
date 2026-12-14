import Foundation
import UserNotifications
import UIKit
import Observation

// MARK: - Идентификаторы

enum ReminderID {
    static let category = "DOSE"
    static let takenAction = "TAKEN"
    static let snoozeAction = "SNOOZE"
    static let snoozeMinutes = 15

    // Все запланированные напоминания начинаются с "dose." —
    // по этому префиксу их можно пересобрать целиком, не трогая «отложенные».
    static func main(_ day: String, _ key: String) -> String { "dose.\(day).\(key).main" }
    static func again(_ day: String, _ key: String) -> String { "dose.\(day).\(key).again" }
    static func snooze(_ day: String, _ key: String) -> String { "snooze.\(day).\(key)" }
    static let refill = "dose.refill"
}

// MARK: - План напоминаний

struct PlannedReminder: Sendable {
    let id: String
    let fireDate: Date
    let title: String
    let body: String
    let day: String
    let key: String
    let threadID: String
    let withActions: Bool

    func request() -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = threadID
        if withActions {
            content.categoryIdentifier = ReminderID.category
            content.userInfo = ["day": day, "key": key]
        }
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}

/// iOS хранит не больше 64 запланированных локальных уведомлений.
/// Поэтому планируем «скользящее окно» вперёд (до 14 дней, не больше 60 штук)
/// и пересобираем его при каждом запуске, изменении схемы или отметке приёма.
/// В конце окна ставится напоминание «открой приложение», чтобы окно не кончилось незаметно.
enum ReminderPlanner {
    static let horizonDays = 14
    static let limit = 60

    static func plan(meds: [Medication],
                     taken: [String: Set<String>],
                     settings: ReminderSettings,
                     now: Date,
                     calendar: Calendar = .current) -> [PlannedReminder] {
        var items: [PlannedReminder] = []
        let startOfToday = calendar.startOfDay(for: now)

        for offset in 0..<horizonDays {
            guard let date = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
            let day = Day.key(date)
            let weekday = Day.weekdayIndex(date)

            for med in meds {
                guard let period = med.activePeriod(on: day), period.days.contains(weekday) else { continue }

                for slot in period.slots {
                    let key = "\(med.id.uuidString)|\(slot.timeString)"
                    if taken[day]?.contains(key) == true { continue }
                    guard let fire = calendar.date(bySettingHour: slot.minutes / 60,
                                                   minute: slot.minutes % 60,
                                                   second: 0,
                                                   of: date) else { continue }

                    let what = slot.dose.isEmpty ? med.name : "\(med.name), \(slot.dose)"
                    let note = med.note.isEmpty ? "" : "\n\(med.note)"
                    let thread = "dose.\(day).\(slot.timeString)"

                    if fire > now {
                        items.append(PlannedReminder(
                            id: ReminderID.main(day, key),
                            fireDate: fire,
                            title: "Пора принять лекарство",
                            body: what + note,
                            day: day, key: key, threadID: thread, withActions: true))
                    }

                    if settings.followUpEnabled,
                       let again = calendar.date(byAdding: .minute, value: settings.followUpMinutes, to: fire),
                       again > now {
                        items.append(PlannedReminder(
                            id: ReminderID.again(day, key),
                            fireDate: again,
                            title: "Приём ещё не отмечен",
                            body: "\(what). Если уже принял(а) — отметь. Если нет — самое время.",
                            day: day, key: key, threadID: thread, withActions: true))
                    }
                }
            }
        }

        guard !items.isEmpty else { return [] }
        items.sort { $0.fireDate < $1.fireDate }

        var kept = items
        let refillAt: Date
        if items.count > limit {
            kept = Array(items.prefix(limit - 1))
            refillAt = (kept.last?.fireDate ?? now).addingTimeInterval(5 * 60)
        } else {
            let horizonEnd = calendar.date(byAdding: .day, value: horizonDays, to: startOfToday) ?? now
            refillAt = horizonEnd.addingTimeInterval(10 * 3600)
        }

        kept.append(PlannedReminder(
            id: ReminderID.refill,
            fireDate: refillAt,
            title: "Напоминания скоро закончатся",
            body: "Открой «Тёплый хвост», чтобы они продолжились.",
            day: "", key: "", threadID: "refill", withActions: false))
        return kept
    }
}

// MARK: - Менеджер уведомлений

@MainActor
@Observable
final class NotificationManager {
    static let shared = NotificationManager()

    private(set) var status: UNAuthorizationStatus = .notDetermined

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var inFlight: Task<Void, Never>?

    private init() {}

    var isAuthorized: Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    func refreshStatus() async {
        status = await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        await refreshStatus()
        return granted
    }

    /// Кнопки действий под уведомлением.
    func registerCategories() {
        let taken = UNNotificationAction(identifier: ReminderID.takenAction,
                                         title: "Принял(а)",
                                         options: [])
        let snooze = UNNotificationAction(identifier: ReminderID.snoozeAction,
                                          title: "Напомнить через \(ReminderID.snoozeMinutes) мин",
                                          options: [])
        let category = UNNotificationCategory(identifier: ReminderID.category,
                                              actions: [taken, snooze],
                                              intentIdentifiers: [],
                                              options: [])
        center.setNotificationCategories([category])
    }

    /// Заменяет все запланированные напоминания новым планом.
    /// Вызовы выстраиваются в очередь, чтобы быстрые изменения не перемешались.
    func apply(_ plan: [PlannedReminder]) {
        let previous = inFlight
        inFlight = Task {
            await previous?.value
            let pending = await center.pendingNotificationRequests()
            let stale = pending.map(\.identifier).filter { $0.hasPrefix("dose.") }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            for item in plan {
                try? await center.add(item.request())
            }
        }
    }

    /// Приём отмечен — убираем его напоминания (и уже показанные тоже).
    func cancel(day: String, key: String) {
        let ids = [ReminderID.main(day, key), ReminderID.again(day, key), ReminderID.snooze(day, key)]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// «Напомнить через 15 минут»
    func scheduleSnooze(day: String, key: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = ReminderID.category
        content.userInfo = ["day": day, "key": key]
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: TimeInterval(ReminderID.snoozeMinutes * 60), repeats: false)
        let request = UNNotificationRequest(identifier: ReminderID.snooze(day, key),
                                            content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }

    /// Тестовое уведомление через 5 секунд (кнопка в настройках).
    func sendTest() async {
        if status == .notDetermined { await requestAuthorization() }
        guard isAuthorized else { return }
        let content = UNMutableNotificationContent()
        content.title = "Тёплый хвост"
        content.body = "Так будут выглядеть напоминания о лекарствах."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(identifier: "test.\(UUID().uuidString)",
                                            content: content, trigger: trigger)
        try? await center.add(request)
    }

    func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Делегат (реакция на уведомления)

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    /// Когда приложение открыто — всё равно показываем баннер со звуком.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Нажатие на уведомление или на кнопку действия.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let content = response.notification.request.content
        let day = content.userInfo["day"] as? String
        let key = content.userInfo["key"] as? String
        let title = content.title
        let body = content.body

        await MainActor.run {
            AppStore.shared.handleNotification(action: action, day: day, key: key, title: title, body: body)
        }
    }
}
