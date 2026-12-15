import Foundation

// MARK: - Даты

/// Дата без времени хранится строкой «yyyy-MM-dd» (как в прототипе):
/// так схемы приёма и отметки не «плывут» при смене часового пояса.
enum Day {
    static let names = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let prettyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM"
        return f
    }()

    private static let stampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM, HH:mm"
        return f
    }()

    static func key(_ date: Date = Date()) -> String {
        keyFormatter.string(from: date)
    }

    static func key(daysAgo n: Int, from now: Date = Date()) -> String {
        key(Calendar.current.date(byAdding: .day, value: -n, to: now) ?? now)
    }

    static func date(_ key: String) -> Date {
        keyFormatter.date(from: key) ?? Date()
    }

    /// 0 = понедельник … 6 = воскресенье
    static func weekdayIndex(_ date: Date) -> Int {
        (Calendar.current.component(.weekday, from: date) + 5) % 7
    }

    static func weekdayIndex(key: String) -> Int {
        weekdayIndex(date(key))
    }

    static func pretty(_ key: String) -> String {
        prettyFormatter.string(from: date(key))
    }

    static func stamp(_ date: Date) -> String {
        stampFormatter.string(from: date)
    }

    static func minutesSinceMidnight(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

// MARK: - Лекарства

struct DoseSlot: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Минуты от полуночи (9:00 = 540)
    var minutes: Int
    var dose: String = ""

    var timeString: String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

struct DosePeriod: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Схема действует с этой даты («yyyy-MM-dd»)
    var from: String
    /// 0 = Пн … 6 = Вс
    var days: Set<Int> = Set(0...6)
    var slots: [DoseSlot]
}

struct Medication: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var note: String = ""
    var periods: [DosePeriod]

    /// Схема, действующая в указанный день: последняя из тех, что уже началась.
    func activePeriod(on day: String) -> DosePeriod? {
        periods.filter { $0.from <= day }.max { $0.from < $1.from }
    }

    static func blank() -> Medication {
        Medication(name: "", periods: [
            DosePeriod(from: Day.key(), slots: [DoseSlot(minutes: 9 * 60)])
        ])
    }
}

/// Конкретный приём лекарства в конкретный день.
struct DoseItem: Identifiable, Hashable {
    let medID: UUID
    let medName: String
    let note: String
    let slot: DoseSlot
    let day: String

    /// Ключ отметки «принято»: лекарство + время (как в прототипе).
    var key: String { "\(medID.uuidString)|\(slot.timeString)" }
    var id: String { "\(day)|\(key)" }
}

// MARK: - Дневник

enum FieldType: String, Codable, CaseIterable, Identifiable {
    case text, textscale, scale

    var id: String { rawValue }

    var title: String {
        switch self {
        case .text: return "Текст"
        case .textscale: return "Текст и оценка 0–100"
        case .scale: return "Только оценка 0–100"
        }
    }
}

struct DiaryField: Codable, Identifiable, Hashable {
    var id: String
    var label: String
    var hint: String
    var type: FieldType
    var unit: String = ""
    var on: Bool = true

static let defaults: [DiaryField] = [
    // По умолчанию
    DiaryField(id: "sit", label: "Ситуация",
               hint: "Что произошло? Только факты, без мыслей и эмоций.",
               type: .text),
    DiaryField(id: "th", label: "Мысли",
               hint: "Что пронеслось в голове?",
               type: .text),
    DiaryField(id: "emo", label: "Эмоции",
               hint: "Свои чувства в этот момент, что было с настроением?",
               type: .text),
    DiaryField(id: "react", label: "Реакция",
               hint: "Что происходило с телом? Как оно реагировало?",
               type: .text),

    // Дополнительно (выключено по умолчанию)
    DiaryField(id: "pro", label: "Что говорит за эту мысль",
               hint: "Только факты, не чувства и не предположения.",
               type: .text, on: false),
    DiaryField(id: "con", label: "Что говорит против",
               hint: "Что не вписывается в эту мысль? Были ли случаи, когда было иначе?",
               type: .text, on: false),
    DiaryField(id: "dist", label: "Когнитивное искажение",
               hint: "Не похожа ли мысль на «всё или ничего», «катастрофизацию», «чтение мыслей», «навешивание ярлыка»? Если сложно определить — пропусти.",
               type: .text, on: false),
    DiaryField(id: "alt", label: "Альтернативный ответ",
               hint: "Взгляд, который учитывает больше фактов. Что бы ты сказал близкому человеку в такой ситуации? Что на самом деле вероятнее всего? Оцени, насколько этот ответ кажется правдой сейчас.",
               type: .textscale, unit: "Вера в ответ, %", on: false),
    DiaryField(id: "rb", label: "Результат: вера в мысль",
               hint: "Оцени первую мысль заново. Если число не изменилось — это тоже нормально, особенно при сильной эмоции.",
               type: .scale, unit: "Вера в мысль сейчас, %", on: false),
    DiaryField(id: "re", label: "Результат: сила эмоции",
               hint: "Оцени ту же эмоцию ещё раз. Даже небольшое снижение — результат. Если не изменилась, это тоже информация.",
               type: .scale, unit: "Сила эмоции сейчас, %", on: false),
    DiaryField(id: "next", label: "Что дальше",
               hint: "Какой маленький шаг можно сделать прямо сейчас или что хочется сделать иначе?",
               type: .text, on: false)
]
}

struct EntryRow: Codable, Identifiable, Hashable {
    /// id поля дневника: sit, th, emo, rb, re или свой
    var id: String
    var label: String
    var unit: String
    var text: String
    var number: Int?
}

struct DiaryEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var rows: [EntryRow]

    func number(_ fieldID: String) -> Int? {
        rows.first { $0.id == fieldID }?.number
    }

    func text(_ fieldID: String) -> String {
        rows.first { $0.id == fieldID }?.text ?? ""
    }

    /// Строка, которая показывается в свёрнутой карточке.
    var leadRow: EntryRow? {
        rows.first { $0.id == "sit" && !$0.text.isEmpty }
            ?? rows.first { !$0.text.isEmpty }
            ?? rows.first
    }

    /// «Было → стало» для пар «мысль → результат» и «эмоция → результат».
    var deltas: [(label: String, from: Int, to: Int)] {
        var result: [(label: String, from: Int, to: Int)] = []
        if let a = number("th"), let b = number("rb") { result.append(("Вера в мысль", a, b)) }
        if let a = number("emo"), let b = number("re") { result.append(("Сила эмоции", a, b)) }
        return result
    }
}

/// Черновик новой записи на главной.
struct FieldDraft {
    var text: String = ""
    var number: Int?
}

// MARK: - Настройки

struct ReminderSettings: Codable, Equatable {
    var enabled = true
    var followUpEnabled = true
    var followUpMinutes = 30
}
