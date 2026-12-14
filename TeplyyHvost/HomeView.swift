import SwiftUI

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @State private var speech = SpeechRecognizer()
    @State private var messageIndex = 0
    @State private var validation = ""

    private static let motivation = [
        "Ты уже делаешь важное — заботишься о себе.",
        "Не нужно справляться идеально. Достаточно сегодняшнего шага.",
        "Плохие дни проходят, даже когда в это не верится.",
        "Мысль — ещё не факт. Давай посмотрим на неё вместе.",
        "Устал(а)? Отдых — тоже работа.",
        "Маленькое дело сегодня лучше большого «когда-нибудь»."
    ]

    /// Реплика кота: сначала «достижения» дня, потом поддержка. Нажатие на кота листает дальше.
    private var greeting: (text: String, happy: Bool) {
        let doses = store.doses()
        var special: [String] = []
        if !doses.isEmpty && doses.allSatisfy({ store.isTaken($0) }) {
            special.append("Все лекарства на сегодня приняты. Это настоящая забота о себе.")
        }
        if store.hasEntryToday {
            special.append("Запись на сегодня есть. Замечать свои мысли — уже половина работы.")
        }
        let all = special + Self.motivation
        let k = messageIndex % all.count
        return (all[k], k < special.count)
    }

    var body: some View {
        let g = greeting
        Screen {
            Hello(happy: g.happy, title: g.text, onCatTap: { messageIndex += 1 })
            ReminderBanner()
            // Раз в минуту пересчитываем «пора принять»
            TimelineView(.everyMinute) { context in
                TodayMedsCard(now: context.date)
            }
            newEntryCard
        }
        .onDisappear { speech.stop() }
    }

    private var newEntryCard: some View {
        let active = store.fields.filter(\.on)
        let note = speech.message ?? validation

        return VStack(alignment: .leading, spacing: 0) {
            Text("Новая запись")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            if active.isEmpty {
                Text("Все поля скрыты. Включи их в настройках.")
                    .foregroundStyle(Theme.mute)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else {
                ForEach(active) { field in
                    DiaryFieldInput(field: field, speech: speech)
                }
            }

            if !note.isEmpty {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.mute)
                    .padding(.top, 8)
            }

            Button("Сохранить запись") { save() }
                .buttonStyle(.app())
                .padding(.top, 16)
        }
        .card()
    }

    private func save() {
        speech.stop()
        if store.saveEntry() {
            validation = ""
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            validation = "Заполни хотя бы одно поле."
        }
    }
}

// MARK: - Лекарства сегодня

struct TodayMedsCard: View {
    @Environment(AppStore.self) private var store
    let now: Date

    var body: some View {
        let doses = store.doses(on: now)
        let nowMinutes = Day.minutesSinceMidnight(now)
        let left = doses.filter { !store.isTaken($0) }.count

        VStack(alignment: .leading, spacing: 0) {
            Text("Лекарства сегодня")
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .padding(.bottom, 8)

            if doses.isEmpty {
                Text(store.meds.isEmpty
                     ? "Добавь лекарство на вкладке «Лекарства» — и Мими будет напоминать."
                     : "На сегодня приёмов нет")
                    .foregroundStyle(Theme.mute)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            } else {
                ForEach(Array(doses.enumerated()), id: \.element.id) { index, item in
                    let taken = store.isTaken(item)
                    if index > 0 { Divider().overlay(Theme.line) }
                    DoseRow(item: item,
                            taken: taken,
                            late: !taken && item.slot.minutes < nowMinutes) {
                        store.toggleTaken(item)
                    }
                }
                Text(left > 0 ? "Осталось на сегодня: \(left)" : "Всё принято на сегодня.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mute)
                    .padding(.top, 8)
            }
        }
        .card()
    }
}

struct DoseRow: View {
    let item: DoseItem
    let taken: Bool
    let late: Bool
    let onToggle: () -> Void

    var body: some View {
        let detail = [item.slot.dose, late ? "пора принять" : ""]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        HStack(spacing: 12) {
            Text(item.slot.timeString)
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .frame(width: 52, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.medName)
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.ink)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(late ? Theme.rose : Theme.mute)
                }
            }
            Spacer(minLength: 0)

            Button(action: onToggle) {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.on)
                    .opacity(taken ? 1 : 0)
                    .frame(width: 38, height: 38)
                    .background(taken ? Theme.sage : Color.clear, in: Circle())
                    .overlay(Circle().stroke(taken ? Theme.sage : (late ? Theme.rose : Theme.line), lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(taken ? "Приём отмечен. Нажми, чтобы снять отметку" : "Отметить приём")
            .sensoryFeedback(.success, trigger: taken) { _, new in new }
        }
        .padding(.vertical, 12)
    }
}

// MARK: - Поле дневника

struct DiaryFieldInput: View {
    @Environment(AppStore.self) private var store
    let field: DiaryField
    var speech: SpeechRecognizer

    private var recording: Bool { speech.activeFieldID == field.id }

    private var textBinding: Binding<String> {
        Binding(
            get: { store.draft[field.id]?.text ?? "" },
            set: { store.draft[field.id, default: FieldDraft()].text = $0 }
        )
    }

    private var numberBinding: Binding<Double> {
        Binding(
            get: { Double(store.draft[field.id]?.number ?? 50) },
            set: { store.draft[field.id, default: FieldDraft()].number = Int($0) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(field.label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 14)

            if !field.hint.isEmpty {
                Text(field.hint)
                    .font(.caption)
                    .foregroundStyle(Theme.mute)
                    .padding(.bottom, 4)
            }

            if field.type != .scale {
                HStack(alignment: .top, spacing: 8) {
                    TextField("", text: textBinding, axis: .vertical)
                        .lineLimit(1...8)
                        .appField()
                    micButton
                }
            }

            if field.type != .text {
                HStack(spacing: 10) {
                    Text(field.unit.isEmpty ? "Оценка 0–100" : field.unit)
                        .font(.footnote)
                        .foregroundStyle(Theme.mute)
                    Text(store.draft[field.id]?.number.map(String.init) ?? "—")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 30, alignment: .trailing)
                    Slider(value: numberBinding, in: 0...100, step: 5)
                        .tint(Theme.sage)
                }
                .padding(.top, 4)
            }
        }
    }

    private var micButton: some View {
        Button {
            speech.toggle(fieldID: field.id, currentText: store.draft[field.id]?.text ?? "") { text in
                store.draft[field.id, default: FieldDraft()].text = text
            }
        } label: {
            Image(systemName: recording ? "stop.fill" : "mic")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(recording ? Theme.on : Theme.sage)
                .frame(width: 38, height: 38)
                .background(recording ? Theme.rose : Color.clear, in: Circle())
                .overlay(Circle().stroke(recording ? Theme.rose : Theme.line, lineWidth: 1))
                .symbolEffect(.pulse, isActive: recording)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(recording ? "Остановить голосовой ввод" : "Голосовой ввод")
    }
}

// MARK: - Баннер про разрешение на уведомления

/// Показывается только тогда, когда напоминания включены, лекарства есть,
/// а iOS ещё не разрешила (или запретила) уведомления.
struct ReminderBanner: View {
    @Environment(AppStore.self) private var store
    var requireMeds = true
    private let manager = NotificationManager.shared

    var body: some View {
        let needed = store.settings.enabled
            && (!requireMeds || !store.meds.isEmpty)
            && (manager.status == .notDetermined || manager.status == .denied)

        if needed {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "bell.badge")
                        .foregroundStyle(Theme.sage)
                    Text(manager.status == .denied
                         ? "Уведомления выключены в настройках iOS, поэтому напоминаний о лекарствах не будет."
                         : "Включить напоминания о приёме лекарств? Мими пришлёт уведомление вовремя.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                }
                if manager.status == .denied {
                    Button("Открыть настройки iOS") { manager.openSystemSettings() }
                        .buttonStyle(.app(.soft))
                } else {
                    Button("Включить напоминания") {
                        Task { await store.requestReminderPermission() }
                    }
                    .buttonStyle(.app())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.sageTint, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
