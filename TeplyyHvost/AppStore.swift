import Foundation
import Observation

enum AppTab: String, CaseIterable, Identifiable {
    case home, meds, diary, info, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Главная"
        case .meds: return "Лекарства"
        case .diary: return "Дневник"
        case .info: return "Что со мной?"
        case .settings: return "Настройки"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house"
        case .meds: return "pills"
        case .diary: return "book"
        case .info: return "questionmark.circle"
        case .settings: return "gearshape"
        }
    }
}

struct StatCard: Identifiable {
    var id: String { title }
    let title: String
    let value: String
    let subtitle: String
}

/// Всё, что сохраняется на диск.
private struct Snapshot: Codable {
    var meds: [Medication] = []
    var taken: [String: Set<String>] = [:]
    var entries: [DiaryEntry] = []
    var fields: [DiaryField] = DiaryField.defaults
    var settings = ReminderSettings()

    init() {}

    // Терпимое чтение: если в будущем добавятся новые ключи, старые файлы не сломаются.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        meds = try c.decodeIfPresent([Medication].self, forKey: .meds) ?? []
        taken = try c.decodeIfPresent([String: Set<String>].self, forKey: .taken) ?? [:]
        entries = try c.decodeIfPresent([DiaryEntry].self, forKey: .entries) ?? []
        fields = try c.decodeIfPresent([DiaryField].self, forKey: .fields) ?? DiaryField.defaults
        settings = try c.decodeIfPresent(ReminderSettings.self, forKey: .settings) ?? ReminderSettings()
    }
}

@MainActor
@Observable
final class AppStore {
    static let shared = AppStore()

    private(set) var meds: [Medication] = []
    private(set) var taken: [String: Set<String>] = [:]
    private(set) var entries: [DiaryEntry] = []
    private(set) var fields: [DiaryField] = DiaryField.defaults
    private(set) var settings = ReminderSettings()

    /// Черновик новой записи (не сохраняется на диск)
    var draft: [String: FieldDraft] = [:]
    var selectedTab: AppTab = .home

    @ObservationIgnored private let fileURL: URL

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("state.json")
        load()
    }

    // MARK: Сохранение

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            let s = try JSONDecoder().decode(Snapshot.self, from: data)
            meds = s.meds
            taken = s.taken
            entries = s.entries
            fields = s.fields
            settings = s.settings
        } catch {
            // Не затираем повреждённый файл молча — оставляем копию рядом.
            let backup = fileURL.deletingLastPathComponent().appendingPathComponent("state.corrupt.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: fileURL, to: backup)
        }
    }

    private func persist() {
        var s = Snapshot()
        s.meds = meds
        s.taken = taken
        s.entries = entries
        s.fields = fields
        s.settings = settings
        guard let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Сохранить + пересобрать напоминания.
    private func changed() {
        persist()
        rescheduleReminders()
    }

    // MARK: Лекарства

    func saveMed(_ med: Medication) {
        var m = med
        m.name = m.name.trimmingCharacters(in: .whitespacesAndNewlines)
        m.note = m.note.trimmingCharacters(in: .whitespacesAndNewlines)
        for i in m.periods.indices {
            m.periods[i].slots.sort { $0.minutes < $1.minutes }
        }
        if let i = meds.firstIndex(where: { $0.id == m.id }) {
            meds[i] = m
        } else {
            meds.append(m)
        }
        changed()
    }

    func deleteMed(_ id: UUID) {
        meds.removeAll { $0.id == id }
        changed()
    }

    /// Приёмы на указанный день (по умолчанию — сегодня), по времени.
    func doses(on date: Date = Date()) -> [DoseItem] {
        let day = Day.key(date)
        let weekday = Day.weekdayIndex(date)
        var result: [DoseItem] = []
        for med in meds {
            guard let period = med.activePeriod(on: day), period.days.contains(weekday) else { continue }
            for slot in period.slots {
                result.append(DoseItem(medID: med.id, medName: med.name, note: med.note, slot: slot, day: day))
            }
        }
        return result.sorted { $0.slot.minutes < $1.slot.minutes }
    }

    func isTaken(_ item: DoseItem) -> Bool {
        taken[item.day]?.contains(item.key) == true
    }

    func toggleTaken(_ item: DoseItem) {
        var set = taken[item.day] ?? []
        if set.contains(item.key) {
            set.remove(item.key)
        } else {
            set.insert(item.key)
            NotificationManager.shared.cancel(day: item.day, key: item.key)
        }
        taken[item.day] = set
        changed()
    }

    /// Отметка из уведомления (кнопка «Принял(а)»).
    func markTaken(day: String, key: String) {
        var set = taken[day] ?? []
        set.insert(key)
        taken[day] = set
        NotificationManager.shared.cancel(day: day, key: key)
        changed()
    }

    // MARK: Реакция на уведомления

    func handleNotification(action: String, day: String?, key: String?, title: String, body: String) {
        switch action {
        case ReminderID.takenAction:
            if let day, let key { markTaken(day: day, key: key) }
        case ReminderID.snoozeAction:
            if let day, let key {
                NotificationManager.shared.scheduleSnooze(day: day, key: key, title: title, body: body)
            }
        default:
            selectedTab = .home
        }
    }

    // MARK: Настройки напоминаний

    func setRemindersEnabled(_ value: Bool) async {
        settings.enabled = value
        persist()
        if value, NotificationManager.shared.status == .notDetermined {
            await NotificationManager.shared.requestAuthorization()
        }
        rescheduleReminders()
    }

    func setFollowUp(enabled: Bool) {
        settings.followUpEnabled = enabled
        changed()
    }

    func setFollowUp(minutes: Int) {
        settings.followUpMinutes = minutes
        changed()
    }

    func requestReminderPermission() async {
        await NotificationManager.shared.requestAuthorization()
        rescheduleReminders()
    }

    /// Пересобирает окно напоминаний. Безопасно вызывать сколько угодно раз.
    func rescheduleReminders() {
        Task { [self] in
            let manager = NotificationManager.shared
            // Статус обновляем перед расчётом: при запуске «из уведомления» он ещё не известен.
            await manager.refreshStatus()
            let plan: [PlannedReminder]
            if settings.enabled && manager.isAuthorized {
                plan = ReminderPlanner.plan(meds: meds, taken: taken, settings: settings, now: Date())
            } else {
                plan = []
            }
            manager.apply(plan)
        }
    }

    // MARK: Дневник

    var hasEntryToday: Bool {
        entries.contains { Calendar.current.isDateInToday($0.date) }
    }

    /// Сохраняет черновик. Возвращает false, если ни одно поле не заполнено.
    @discardableResult
    func saveEntry() -> Bool {
        let rows: [EntryRow] = fields.filter(\.on).compactMap { f in
            let d = draft[f.id] ?? FieldDraft()
            let text = d.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty || d.number != nil else { return nil }
            return EntryRow(id: f.id,
                            label: f.label,
                            unit: f.unit.isEmpty ? "Оценка" : f.unit,
                            text: text,
                            number: d.number)
        }
        guard !rows.isEmpty else { return false }
        entries.insert(DiaryEntry(date: Date(), rows: rows), at: 0)
        draft = [:]
        persist()
        selectedTab = .diary
        return true
    }

    // MARK: Поля дневника

    func moveField(_ id: String, by delta: Int) {
        guard let i = fields.firstIndex(where: { $0.id == id }) else { return }
        let j = i + delta
        guard fields.indices.contains(j) else { return }
        fields.swapAt(i, j)
        persist()
    }

    func toggleField(_ id: String) {
        guard let i = fields.firstIndex(where: { $0.id == id }) else { return }
        fields[i].on.toggle()
        persist()
    }

    func saveField(_ field: DiaryField) {
        var f = field
        f.label = f.label.trimmingCharacters(in: .whitespacesAndNewlines)
        if f.type != .text && f.unit.isEmpty { f.unit = "Оценка 0–100" }
        if let i = fields.firstIndex(where: { $0.id == f.id }) {
            fields[i] = f
        } else {
            fields.append(f)
        }
        persist()
    }

    func deleteField(_ id: String) {
        fields.removeAll { $0.id == id }
        persist()
    }

    func resetFields() {
        fields = DiaryField.defaults
        persist()
    }

    // MARK: Статистика

    func statCards(now: Date = Date()) -> [StatCard] {
        func avg(_ a: [Int]) -> Int? {
            a.isEmpty ? nil : Int((Double(a.reduce(0, +)) / Double(a.count)).rounded())
        }
        func signed(_ n: Int) -> String { n > 0 ? "+\(n)" : "\(n)" }

        let todayKey = Day.key(now)
        let weekStart = Day.key(daysAgo: 6, from: now)
        let prevStart = Day.key(daysAgo: 13, from: now)

        let days = Set(entries.map { Day.key($0.date) })
        let week = entries.filter { Day.key($0.date) >= weekStart }
        let prevWeek = entries.filter {
            let k = Day.key($0.date)
            return k < weekStart && k >= prevStart
        }

        // Серия дней подряд с записью (если сегодня записи ещё нет — считаем со вчерашнего дня)
        var streak = 0
        var i = days.contains(todayKey) ? 0 : 1
        while days.contains(Day.key(daysAgo: i, from: now)) {
            streak += 1
            i += 1
        }

        let emo = avg(week.compactMap { $0.number("emo") })
        let emoPrev = avg(prevWeek.compactMap { $0.number("emo") })
        let shift = avg(entries.compactMap { e -> Int? in
            guard let a = e.number("th"), let b = e.number("rb") else { return nil }
            return b - a
        })

        var counts: [String: Int] = [:]
        for e in entries {
            let t = e.text("emo").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !t.isEmpty { counts[t, default: 0] += 1 }
        }
        let top = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3)

        // Лекарства за 7 дней. Приёмы, время которых сегодня ещё не наступило, не считаем.
        var scheduled = 0
        var done = 0
        let nowMinutes = Day.minutesSinceMidnight(now)
        for n in 0..<7 {
            let date = Calendar.current.date(byAdding: .day, value: -n, to: now) ?? now
            let day = Day.key(date)
            let weekday = Day.weekdayIndex(date)
            for med in meds {
                guard let p = med.activePeriod(on: day), p.days.contains(weekday) else { continue }
                for slot in p.slots {
                    let isDone = taken[day]?.contains("\(med.id.uuidString)|\(slot.timeString)") == true
                    if n == 0 && slot.minutes > nowMinutes && !isDone { continue }
                    scheduled += 1
                    if isDone { done += 1 }
                }
            }
        }

        let emoSub: String
        if emo == nil { emoSub = "пока нет данных" }
        else if let emo, let emoPrev { emoSub = "\(signed(emo - emoPrev)) к прошлой неделе" }
        else { emoSub = "за 7 дней" }

        return [
            StatCard(title: "Записей за 7 дней", value: "\(week.count)", subtitle: "всего \(entries.count)"),
            StatCard(title: "Серия дней", value: "\(streak)", subtitle: streak > 0 ? "подряд с записью" : "начни сегодня"),
            StatCard(title: "Сила эмоции, среднее", value: emo.map(String.init) ?? "—", subtitle: emoSub),
            StatCard(title: "Сдвиг веры в мысль",
                     value: shift.map(signed) ?? "—",
                     subtitle: shift == nil ? "заполни «Результат»" : "в среднем за запись"),
            StatCard(title: "Частые эмоции",
                     value: top.isEmpty ? "—" : top.map(\.key).joined(separator: ", "),
                     subtitle: top.isEmpty ? "пока нет" : top.map { "\($0.value)" }.joined(separator: " · ") + " раз"),
            StatCard(title: "Лекарства за 7 дней",
                     value: scheduled > 0 ? "\(Int((Double(done) / Double(scheduled) * 100).rounded()))%" : "—",
                     subtitle: scheduled > 0 ? "принято \(done) из \(scheduled)" : "нет приёмов")
        ]
    }
}
