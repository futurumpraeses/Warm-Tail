import SwiftUI

struct MedsView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: Medication?
    @State private var editingIsNew = false

    var body: some View {
        Screen {
            Hello(happy: false, title: "Лекарства", subtitle: "Настрой напоминания о приёмах.")
            ReminderBanner()

            if store.meds.isEmpty {
                Text("Пока нет ни одного лекарства. Добавь первое, и оно появится на главной с напоминанием.")
                    .foregroundStyle(Theme.mute)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
                    .card()
            }

            ForEach(store.meds) { med in
                MedCard(med: med) {
                    editingIsNew = false
                    editing = med
                }
            }

            Button {
                editingIsNew = true
                editing = Medication.blank()
            } label: {
                Label("Добавить лекарство", systemImage: "plus")
            }
            .buttonStyle(.app())
        }
        .sheet(item: $editing) { med in
            MedEditorView(medication: med, isNew: editingIsNew)
                .presentationDetents([.large])
                .presentationBackground(Theme.bg)
        }
    }
}

// MARK: - Карточка лекарства

struct MedCard: View {
    let med: Medication
    let onEdit: () -> Void

    private func line(_ p: DosePeriod) -> String {
        let days: String
        if p.days.isEmpty {
            days = "дни не выбраны"
        } else if p.days.count == 7 {
            days = "каждый день"
        } else {
            days = p.days.sorted().map { Day.names[$0] }.joined(separator: ", ")
        }
        let schedule = p.slots
            .sorted { $0.minutes < $1.minutes }
            .map { $0.dose.isEmpty ? $0.timeString : "\($0.timeString) — \($0.dose)" }
            .joined(separator: "; ")
        return "\(days): \(schedule)"
    }

    var body: some View {
        let today = Day.key()
        let current = med.activePeriod(on: today)
        let upcoming = med.periods.filter { $0.from > today }.sorted { $0.from < $1.from }

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(med.name)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button(action: onEdit) { Label("Изменить", systemImage: "pencil") }
                    .buttonStyle(.app(.ghost))
            }

            VStack(alignment: .leading, spacing: 4) {
                if let current {
                    Label("Сейчас · \(line(current))", systemImage: "clock")
                } else {
                    Text("Схема начнётся \(Day.pretty(upcoming.first?.from ?? today))")
                }
                ForEach(upcoming) { p in
                    Text("С \(Day.pretty(p.from)) · \(line(p))")
                }
                if !med.note.isEmpty {
                    Text(med.note)
                }
            }
            .font(.footnote)
            .foregroundStyle(Theme.mute)

            DisclosureGroup("Что за лекарство?") {
                MedInfoView(name: med.name)
                    .padding(.top, 6)
            }
            .font(.subheadline.weight(.medium))
            .tint(Theme.sage)
            .foregroundStyle(Theme.sage)
        }
        .card()
    }
}

// MARK: - Справка о препарате

struct MedicationInfo {
    let side: String
    let reviews: String
    let warning: String
}

enum MedicationCatalog {
    // Поиск идёт по вхождению названия: «Сертралин 50» тоже найдётся.
    static let items: [(key: String, info: MedicationInfo)] = [
        ("венлафлаксин", MedicationInfo(
            side: "Самые частые реакции схожи с остальными СИОЗСН: тошнота; сухость во рту; головокружение; бессонница; обильное потоотделение; нарушения пищеварения; набор или, иногда, потеря веса; седация.",
            reviews: "Подавляет обратный захват двух ключевых нейротрансмиттеров в мозге: серотонина и норадреналина. Проще говоря, он помогает поддерживать эти химические вещества в мозге в течение более длительного времени, что может улучшить настроение и снизить тревожность.",
            warning: "Если пропустить препарат - заметны проявления \"синдрома отмены\", поэтому важно принимать его в одно и тоже время и не прекращать прием препарата без схемы от врача.")),
        ("велаксин", MedicationInfo(
            side: "Самые частые реакции схожи с остальными СИОЗСН: тошнота; сухость во рту; головокружение; бессонница; обильное потоотделение; нарушения пищеварения; набор или, иногда, потеря веса; седация.",
            reviews: "Подавляет обратный захват двух ключевых нейротрансмиттеров в мозге: серотонина и норадреналина. Проще говоря, он помогает поддерживать эти химические вещества в мозге в течение более длительного времени, что может улучшить настроение и снизить тревожность.",
            warning: "Если пропустить препарат - заметны проявления \"синдрома отмены\", поэтому важно принимать его в одно и тоже время и не прекращать прием препарата без схемы от врача.")),
        ("сертралин", MedicationInfo(
            side: "Самые частые реакции: тошнота, жидкий стул, головная боль, изменение сна (сонливость или, наоборот, бессонница), снижение либидо.",
            reviews: "Избирательно повышает уровень серотонина в синаптической щели и почти не затрагивает холинергические, гистаминовые или адренергические рецепторы. За счёт этого он обычно переносится мягче старых антидепрессантов и редко вызывает выраженную сонливость или антихолинергические эффекты",
            warning: "")),
        ("золофт", MedicationInfo(
            side: "Самые частые реакции: тошнота, жидкий стул, головная боль, изменение сна (сонливость или, наоборот, бессонница), снижение либидо.",
            reviews: "Избирательно повышает уровень серотонина в синаптической щели и почти не затрагивает холинергические, гистаминовые или адренергические рецепторы. За счёт этого он обычно переносится мягче старых антидепрессантов и редко вызывает выраженную сонливость или антихолинергические эффекты",
            warning: "")),
        ("асентра", MedicationInfo(
            side: "Самые частые реакции: тошнота, жидкий стул, головная боль, изменение сна (сонливость или, наоборот, бессонница), снижение либидо.",
            reviews: "Избирательно повышает уровень серотонина в синаптической щели и почти не затрагивает холинергические, гистаминовые или адренергические рецепторы. За счёт этого он обычно переносится мягче старых антидепрессантов и редко вызывает выраженную сонливость или антихолинергические эффекты",
            warning: "")),
        ("пароксетин", MedicationInfo(
            side: "В начале приема ощутимо проявляются побочные эффекты: возбуждение; повышение тревоги; нарушения сна; скачки настроения; тошнота; головокружение.",
            reviews: "Антидепрессант из группы СИОЗС (селективных ингибиторов обратного захвата серотонина), который повышает уровень серотонина между нервными клетками, помогая снижать тревогу и выравнивать настроение",
            warning: "При резком прекращении приёма или пропуске доз может возникать выраженный синдром отмены")),
        ("паксил", MedicationInfo(
            side: "В начале приема ощутимо проявляются побочные эффекты: возбуждение; повышение тревоги; нарушения сна; скачки настроения; тошнота; головокружение.",
            reviews: "Антидепрессант из группы СИОЗС (селективных ингибиторов обратного захвата серотонина), который повышает уровень серотонина между нервными клетками, помогая снижать тревогу и выравнивать настроение",
            warning: "При резком прекращении приёма или пропуске доз может возникать выраженный синдром отмены")),
        ("флуоксетин", MedicationInfo(
            side: "Побочные эффекты у Прозака минимальные: головокружение; тошнота; легкие изменения давления; аллергические реакции; очень редко - тахикардия.",
            reviews: "Антидепрессант из группы селективных ингибиторов обратного захвата серотонина (СИОЗС), который повышает доступность серотонина в мозге и помогает при депрессии, тревожных состояниях, ОКР и булимии",
            warning: "Если комбинировать Прозак с антидепрессантами из группы ингибиторов МАО / алкоголем, наркотиками - есть крайне высокий риск серотонинового синдрома: непредсказуемое поведение, психоз, угнетение дыхательного и сосудодвигательного центра вплоть до летального исхода.")),
        ("прозак", MedicationInfo(
            side: "Побочные эффекты у Прозака минимальные: головокружение; тошнота; легкие изменения давления; аллергические реакции; очень редко - тахикардия.",
            reviews: "Антидепрессант из группы селективных ингибиторов обратного захвата серотонина (СИОЗС), который повышает доступность серотонина в мозге и помогает при депрессии, тревожных состояниях, ОКР и булимии",
            warning: "Если комбинировать Прозак с антидепрессантами из группы ингибиторов МАО / алкоголем, наркотиками - есть крайне высокий риск серотонинового синдрома: непредсказуемое поведение, психоз, угнетение дыхательного и сосудодвигательного центра вплоть до летального исхода."))
    ]

    static func info(for name: String) -> MedicationInfo? {
        let n = name.lowercased()
        return items.first { n.contains($0.key) }?.info
    }
}

struct MedInfoView: View {
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let info = MedicationCatalog.info(for: name) {
                Text("**Как работает?** \(info.side)")
                Text("**Побочные реакции.** \(info.reviews)")
                Text("**Важно.** \(info.warning)")
                Text("Обязательно ознакомьтесь с инструкцией к препарату и следуйте указаниям врача.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mute)
            } else {
                Text("Для этого названия справки в приложении пока нет. Подробности смотри в инструкции к препарату или спроси врача или фармацевта.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mute)
            }
        }
        .font(.subheadline)
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.sageTint, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Редактор

struct MedEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var med: Medication
    @State private var confirmDelete = false
    private let isNew: Bool

    init(medication: Medication, isNew: Bool) {
        _med = State(initialValue: medication)
        self.isNew = isNew
    }

    private var canSave: Bool {
        !med.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(isNew ? "Новое лекарство" : "Изменить лекарство")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.ink)

                FieldLabel("Название")
                TextField("Например, сертралин", text: $med.name)
                    .appField()

                ForEach($med.periods) { $period in
                    PeriodEditor(
                        period: $period,
                        title: period.id == med.periods.first?.id ? "Схема приёма" : "Изменение схемы",
                        canRemove: med.periods.count > 1
                    ) {
                        med.periods.removeAll { $0.id == period.id }
                    }
                }

                Button {
                    addPeriod()
                } label: {
                    Label("Изменить дозу с определённой даты", systemImage: "plus")
                }
                .buttonStyle(.app(.soft))
                .padding(.top, 12)

                FieldLabel("Заметка (назначение врача)")
                TextField("Например: после еды", text: $med.note)
                    .appField()

                if !med.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    MedInfoView(name: med.name)
                        .padding(.top, 14)
                }

                HStack {
                    Button("Сохранить") {
                        store.saveMed(med)
                        dismiss()
                    }
                    .buttonStyle(.app())
                    .disabled(!canSave)
                    .opacity(canSave ? 1 : 0.5)

                    Button("Отмена") { dismiss() }
                        .buttonStyle(.app(.ghost))

                    Spacer()

                    if !isNew {
                        Button("Удалить") { confirmDelete = true }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.rose)
                            .fontWeight(.semibold)
                    }
                }
                .padding(.top, 20)
            }
            .padding(18)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bg)
        .confirmationDialog("Удалить «\(med.name)»?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                store.deleteMed(med.id)
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Напоминания об этом лекарстве тоже исчезнут.")
        }
    }

    private func addPeriod() {
        guard let last = med.periods.last else { return }
        // Копия последней схемы с новыми идентификаторами — дальше её правят.
        let copy = DosePeriod(
            from: Day.key(),
            days: last.days,
            slots: last.slots.map { DoseSlot(minutes: $0.minutes, dose: $0.dose) }
        )
        med.periods.append(copy)
    }
}

struct PeriodEditor: View {
    @Binding var period: DosePeriod
    let title: String
    let canRemove: Bool
    let onRemove: () -> Void

    private var dateBinding: Binding<Date> {
        Binding(
            get: { Day.date(period.from) },
            set: { period.from = Day.key($0) }
        )
    }

    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes.wrappedValue / 60,
                                      minute: minutes.wrappedValue % 60,
                                      second: 0, of: Date()) ?? Date()
            },
            set: { minutes.wrappedValue = Day.minutesSinceMidnight($0) }
        )
    }

    private func toggleDay(_ i: Int) {
        if period.days.contains(i) { period.days.remove(i) } else { period.days.insert(i) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.ink)
                Spacer()
                if canRemove {
                    Button(action: onRemove) {
                        Image(systemName: "xmark")
                            .foregroundStyle(Theme.mute)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Убрать схему")
                }
            }

            FieldLabel("Действует с даты")
            HStack {
                DatePicker("", selection: dateBinding, displayedComponents: .date)
                    .labelsHidden()
                Spacer()
            }

            FieldLabel("Дни недели")
            FlowLayout(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Chip(title: Day.names[i], isOn: period.days.contains(i)) { toggleDay(i) }
                }
            }
            if period.days.isEmpty {
                Text("Выбери хотя бы один день, иначе напоминаний не будет.")
                    .font(.caption)
                    .foregroundStyle(Theme.rose)
                    .padding(.top, 4)
            }

            FieldLabel("Приёмы: время и доза")
            ForEach($period.slots) { $slot in
                HStack(spacing: 8) {
                    DatePicker("", selection: timeBinding($slot.minutes), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    TextField("50 мг, ½ таб.", text: $slot.dose)
                        .appField()
                    Button {
                        period.slots.removeAll { $0.id == slot.id }
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(Theme.mute)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Убрать приём")
                }
                .padding(.bottom, 6)
            }

            Button {
                period.slots.append(DoseSlot(minutes: 12 * 60))
            } label: {
                Label("Ещё приём", systemImage: "plus")
            }
            .buttonStyle(.app(.soft))
        }
        .padding(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
        .padding(.top, 12)
    }
}
