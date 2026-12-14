import SwiftUI

struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct DiaryView: View {
    @Environment(AppStore.self) private var store
    @State private var shareFile: ShareFile?
    @State private var notice: String?

    var body: some View {
        Screen {
            ZStack(alignment: .topTrailing) {
                Hello(happy: true, title: "Дневник", subtitle: "Сводка и записи")
                    .padding(.trailing, 44)
                exportMenu
            }

            StatsCarousel(cards: store.statCards())

            if store.entries.isEmpty {
                Text("Записей пока нет. Первую можно сделать на главной.")
                    .foregroundStyle(Theme.mute)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 6)
                    .card()
            } else {
                ForEach(store.entries) { entry in
                    EntryCard(entry: entry)
                }
            }
        }
        .sheet(item: $shareFile) { file in
            ShareSheet(items: [file.url])
        }
        .alert("Дневник", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("Ок", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
    }

    private var exportMenu: some View {
        Menu {
            Button("За 7 дней") { export(days: 7, title: "Последние 7 дней") }
            Button("За 30 дней") { export(days: 30, title: "Последние 30 дней") }
            Button("За всё время") { export(days: nil, title: "Всё время") }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.sage)
                .frame(width: 36, height: 36)
                .overlay(Circle().stroke(Theme.line, lineWidth: 1))
        }
        .accessibilityLabel("Выгрузить в PDF")
    }

    private func export(days: Int?, title: String) {
        var selected = store.entries
        if let days {
            let from = Day.key(daysAgo: days - 1)
            selected = selected.filter { Day.key($0.date) >= from }
        }
        guard !selected.isEmpty else {
            notice = "За выбранный период записей нет."
            return
        }
        do {
            let url = try PDFExporter.makePDF(entries: selected, periodTitle: title)
            shareFile = ShareFile(url: url)
        } catch {
            notice = "Не удалось собрать PDF."
        }
    }
}

// MARK: - Сводка

struct StatsCarousel: View {
    let cards: [StatCard]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(cards) { card in
                    StatCardView(card: card)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, 18, for: .scrollContent)
        .padding(.horizontal, -18)
    }
}

struct StatCardView: View {
    let card: StatCard

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(card.title)
                .font(.footnote)
                .foregroundStyle(Theme.mute)
            Text(card.value)
                .font(.system(size: card.value.count > 6 ? 18 : 30, weight: .semibold))
                .foregroundStyle(Theme.sage)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.vertical, card.value.count > 6 ? 4 : 0)
            Text(card.subtitle)
                .font(.footnote)
                .foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 156, alignment: .leading)
        .frame(minHeight: 108, alignment: .topLeading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
    }
}

// MARK: - Запись

struct EntryCard: View {
    let entry: DiaryEntry
    @State private var expanded = false

    var body: some View {
        let lead = entry.leadRow
        let rest = entry.rows.filter { $0.id != lead?.id }
        let leadText = (lead?.text.isEmpty == false) ? (lead?.text ?? "") : "Без описания"

        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 0) {
                if !entry.deltas.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(Array(entry.deltas.enumerated()), id: \.offset) { _, d in
                            Text("\(d.label): \(d.from) → \(d.to)")
                                .font(.footnote)
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .background(Theme.sageTint, in: Capsule())
                        }
                    }
                    .padding(.top, 8)
                }
                ForEach(rest) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.label)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.mute)
                        if !row.text.isEmpty {
                            Text(row.text)
                                .foregroundStyle(Theme.ink)
                        }
                        if let n = row.number {
                            Text("\(row.unit): \(n)")
                                .font(.footnote)
                                .foregroundStyle(Theme.mute)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(Day.stamp(entry.date))
                    .font(.footnote)
                    .foregroundStyle(Theme.mute)
                Text(leadText)
                    .fontWeight(.medium)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .tint(Theme.sage)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.card)
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.sage).frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
    }
}
