import SwiftUI

struct InfoSection: Identifiable {
    let id: String
    let short: String
    let title: String
    let icon: String
    var paragraphs: [String] = []
    var bullets: [String] = []
    var tail: String? = nil
    var warning = false

    static let all: [InfoSection] = [
        InfoSection(
            id: "what", short: "Что это", title: "Что такое депрессия", icon: "questionmark.circle",
            paragraphs: [
                "Депрессия — не слабость характера и не просто плохое настроение. Это медицинское состояние: подавленность или потеря интереса держатся большую часть дня, почти каждый день, две недели и дольше.",
                "Она влияет на мысли, тело и поведение. Депрессия лечится: помогают психотерапия, лекарства, а чаще их сочетание."
            ]),
        InfoSection(
            id: "sym", short: "Признаки", title: "Как это проявляется", icon: "cloud",
            bullets: [
                "Стойкая подавленность, пустота или раздражительность",
                "Потеря интереса и удовольствия от привычных дел",
                "Усталость, ощущение, что нет сил",
                "Бессонница или, наоборот, слишком много сна",
                "Изменения аппетита и веса",
                "Трудно сосредоточиться и принимать решения",
                "Чувство вины, ненужности, никчёмности",
                "Замедленность или тревожное возбуждение",
                "Мысли о смерти или о том, чтобы причинить себе вред"
            ],
            tail: "Если несколько признаков держатся две недели и дольше, стоит обратиться к врачу. Диагноз ставит специалист."),
        InfoSection(
            id: "why", short: "Причины", title: "Откуда она берётся", icon: "point.3.connected.trianglepath.dotted",
            paragraphs: [
                "Единой причины нет. Обычно складывается сразу несколько факторов: наследственность и биология мозга, гормоны и хронические болезни, тяжёлый стресс и потери, одиночество, привычные способы думать о себе и мире.",
                "Это не чья-то вина: ни твоя, ни твоих близких."
            ]),
        InfoSection(
            id: "help", short: "Помощь", title: "Что помогает", icon: "leaf",
            bullets: [
                "Психотерапия, в том числе когнитивно-поведенческая (КПТ)",
                "Антидепрессанты, которые подбирает врач",
                "Режим: сон, дневной свет, движение, регулярная еда",
                "Поддержка близких и разговоры с ними",
                "Маленькие шаги: даже 5 минут прогулки уже считаются"
            ],
            tail: "Нет сил даже на простое — это симптом, а не лень. Выбери самое маленькое действие и начни с него."),
        InfoSection(
            id: "meds", short: "Лекарства", title: "Про антидепрессанты", icon: "pills",
            paragraphs: [
                "Препарат и дозу подбирает врач. Первые изменения обычно заметны через 2–4 недели, полный эффект — через 6–8. Побочные эффекты часто проходят раньше.",
                "Не бросай приём самостоятельно: лечение продолжают несколько месяцев после улучшения, а отмену делают постепенно. Резкая отмена может вызвать неприятные симптомы и возврат депрессии.",
                "Если пропустил(а) приём, проверь инструкцию или спроси врача или фармацевта. Двойную дозу без совета не принимают.",
                "Таблетки не должны менять личность. Если чувствуешь притупленность или сильные побочки, скажи врачу: схему можно подобрать иначе."
            ]),
        InfoSection(
            id: "cbt", short: "КПТ", title: "Зачем дневник КПТ", icon: "checklist",
            paragraphs: [
                "Он помогает увидеть связь между ситуацией, мыслью и эмоцией и проверить мысль на правдоподобие. Это навык, который укрепляется с практикой."
            ],
            bullets: [
                "Ситуацию записывай фактами, как увидела бы камера",
                "Мысль — дословно, с оценкой веры",
                "Эмоцию — одним словом и силой от 0 до 100",
                "В конце оцени мысль и эмоцию заново"
            ]),
        InfoSection(
            id: "sos", short: "Срочно", title: "Когда нужна срочная помощь", icon: "heart",
            paragraphs: [
                "Если есть мысли умереть или причинить себе вред, особенно если есть план, не оставайся с этим один/одна.",
                "Позвони в службу экстренной помощи (112 во многих странах) или на кризисную линию своей страны, скажи близкому человеку или обратись в ближайшую неотложную помощь. Помощь доступна прямо сейчас."
            ],
            warning: true)
    ]
}

struct InfoView: View {
    @Environment(\.openURL) private var openURL
    @State private var selectedID = "what"

    private var section: InfoSection {
        InfoSection.all.first { $0.id == selectedID } ?? InfoSection.all[0]
    }

    var body: some View {
        let s = section
        Screen {
            Hello(happy: false, title: "Что со мной?", subtitle: "Разберёмся по шагам.")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(InfoSection.all) { item in
                        Chip(title: item.short, isOn: item.id == selectedID) { selectedID = item.id }
                    }
                }
            }
            .contentMargins(.horizontal, 18, for: .scrollContent)
            .padding(.horizontal, -18)

            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: s.icon)
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(s.warning ? Theme.rose : Theme.sage)
                    .frame(width: 76, height: 76)
                    .background(s.warning ? Theme.roseTint : Theme.sageTint, in: Circle())
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 4)

                Text(s.title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)

                ForEach(s.paragraphs, id: \.self) { text in
                    Text(text).foregroundStyle(Theme.ink)
                }

                if !s.bullets.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(s.bullets, id: \.self) { text in
                            HStack(alignment: .top, spacing: 10) {
                                Circle()
                                    .fill(s.warning ? Theme.rose : Theme.sage)
                                    .frame(width: 7, height: 7)
                                    .padding(.top, 8)
                                Text(text).foregroundStyle(Theme.ink)
                            }
                        }
                    }
                }

                if let tail = s.tail {
                    Text(tail).foregroundStyle(Theme.ink)
                }

                if s.warning {
                    Button {
                        if let url = URL(string: "tel:112") { openURL(url) }
                    } label: {
                        Label("Позвонить 112", systemImage: "phone.fill")
                    }
                    .buttonStyle(.app())
                    .padding(.top, 4)
                }
            }
            .card(tint: s.warning ? Theme.roseTint : Theme.card,
                  stroke: s.warning ? Theme.rose : Theme.line)

            Text("Справочный материал, не заменяет консультацию врача.")
                .font(.footnote)
                .foregroundStyle(Theme.mute)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }
}
