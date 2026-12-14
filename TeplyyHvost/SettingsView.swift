import SwiftUI

struct FieldEditContext: Identifiable {
    let id = UUID()
    var field: DiaryField
    var isNew: Bool
}

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: FieldEditContext?
    private let manager = NotificationManager.shared

    var body: some View {
        Screen {
            Hello(happy: false, title: "Настройки",
                  subtitle: "Напоминания и поля дневника можно подстроить под себя.")
            remindersCard
            fieldsCard
        }
        .sheet(item: $editing) { context in
            FieldEditorView(field: context.field, isNew: context.isNew)
                .presentationDetents([.large])
                .presentationBackground(Theme.bg)
        }
    }

    // MARK: Напоминания

    private var remindersCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Напоминания о лекарствах")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            Toggle("Напоминать о приёме", isOn: Binding(
                get: { store.settings.enabled },
                set: { value in Task { await store.setRemindersEnabled(value) } }
            ))
            .tint(Theme.sage)

            ReminderBanner(requireMeds: false)

            if store.settings.enabled {
                Toggle("Повторить, если приём не отмечен", isOn: Binding(
                    get: { store.settings.followUpEnabled },
                    set: { store.setFollowUp(enabled: $0) }
                ))
                .tint(Theme.sage)

                if store.settings.followUpEnabled {
                    Picker("Через", selection: Binding(
                        get: { store.settings.followUpMinutes },
                        set: { store.setFollowUp(minutes: $0) }
                    )) {
                        ForEach([10, 15, 30, 60], id: \.self) { m in
                            Text("\(m) мин").tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if manager.isAuthorized {
                    Text("Уведомления разрешены. На уведомлении есть кнопки «Принял(а)» и «Напомнить через \(ReminderID.snoozeMinutes) мин». Открывай приложение хотя бы раз в пару недель — так напоминания продлеваются.")
                        .font(.footnote)
                        .foregroundStyle(Theme.mute)
                }

                Button("Проверить уведомление") {
                    Task { await manager.sendTest() }
                }
                .buttonStyle(.app(.soft))
            }
        }
        .card()
    }

    // MARK: Поля дневника

    private var fieldsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Поля записи")
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .padding(.bottom, 6)

            ForEach(Array(store.fields.enumerated()), id: \.element.id) { index, field in
                if index > 0 { Divider().overlay(Theme.line) }
                fieldRow(field)
            }

            HStack {
                Button {
                    editing = FieldEditContext(
                        field: DiaryField(id: "c\(Int(Date().timeIntervalSince1970))", label: "", hint: "", type: .text),
                        isNew: true)
                } label: {
                    Label("Добавить поле", systemImage: "plus")
                }
                .buttonStyle(.app(.soft))

                Button("Сбросить") { store.resetFields() }
                    .buttonStyle(.app(.ghost))
            }
            .padding(.top, 12)
        }
        .card()
    }

    private func fieldRow(_ field: DiaryField) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text(field.label)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.ink)
                Text(field.type.title + (field.on ? "" : " · скрыто"))
                    .font(.footnote)
                    .foregroundStyle(Theme.mute)
            }
            HStack(spacing: 0) {
                iconButton("chevron.up", label: "Выше") { store.moveField(field.id, by: -1) }
                iconButton("chevron.down", label: "Ниже") { store.moveField(field.id, by: 1) }
                Button(field.on ? "Скрыть" : "Показать") { store.toggleField(field.id) }
                    .buttonStyle(.app(.ghost))
                Spacer()
                iconButton("pencil", label: "Изменить поле") {
                    editing = FieldEditContext(field: field, isNew: false)
                }
            }
            .padding(.leading, -8)
        }
        .padding(.vertical, 8)
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(.app(.ghost))
        .accessibilityLabel(label)
    }
}

// MARK: - Редактор поля

struct FieldEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var field: DiaryField
    @State private var confirmDelete = false
    private let isNew: Bool

    init(field: DiaryField, isNew: Bool) {
        _field = State(initialValue: field)
        self.isNew = isNew
    }

    private var canSave: Bool {
        !field.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(isNew ? "Новое поле" : "Изменить поле")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.ink)

                FieldLabel("Название")
                TextField("Например: Что помогло", text: $field.label)
                    .appField()

                FieldLabel("Пояснение под названием")
                TextField("", text: $field.hint, axis: .vertical)
                    .lineLimit(2...6)
                    .appField()

                FieldLabel("Тип поля")
                FlowLayout(spacing: 6) {
                    ForEach(FieldType.allCases) { type in
                        Chip(title: type.title, isOn: field.type == type) { field.type = type }
                    }
                }

                if field.type != .text {
                    FieldLabel("Подпись шкалы")
                    TextField("Сила эмоции", text: $field.unit)
                        .appField()
                }

                HStack {
                    Button("Сохранить") {
                        store.saveField(field)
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
        .confirmationDialog("Удалить поле «\(field.label)»?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                store.deleteField(field.id)
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Уже сделанные записи останутся как есть.")
        }
    }
}
