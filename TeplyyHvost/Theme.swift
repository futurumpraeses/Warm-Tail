import SwiftUI
import UIKit

// MARK: - Палитра (из прототипа, светлая и тёмная)

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }

    static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        }
    }
}

enum Theme {
    static let bgUI = UIColor.dynamic(light: 0xF4F0E9, dark: 0x1E1D1B)
    static let cardUI = UIColor.dynamic(light: 0xFBF9F5, dark: 0x282624)
    static let lineUI = UIColor.dynamic(light: 0xE4DDD2, dark: 0x3A3733)

    static let bg = Color(uiColor: bgUI)
    static let card = Color(uiColor: cardUI)
    static let ink = Color(uiColor: .dynamic(light: 0x3A3836, dark: 0xEBE6DF))
    static let mute = Color(uiColor: .dynamic(light: 0x857F78, dark: 0xA09990))
    static let sage = Color(uiColor: .dynamic(light: 0x6B8C7B, dark: 0x93B2A2))
    static let sageTint = Color(uiColor: .dynamic(light: 0xE4EBE5, dark: 0x2C3631))
    static let rose = Color(uiColor: .dynamic(light: 0xB27E7A, dark: 0xD09F9A))
    static let roseTint = Color(uiColor: .dynamic(light: 0xF0E4E0, dark: 0x3A2F2D))
    static let line = Color(uiColor: lineUI)
    static let on = Color(uiColor: .dynamic(light: 0xFFFFFF, dark: 0x1E1D1B))
}

// MARK: - Модификаторы и стили

struct CardStyle: ViewModifier {
    var tint: Color = Theme.card
    var stroke: Color = Theme.line

    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(stroke, lineWidth: 1))
    }
}

struct FieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
    }
}

extension View {
    func card(tint: Color = Theme.card, stroke: Color = Theme.line) -> some View {
        modifier(CardStyle(tint: tint, stroke: stroke))
    }

    func appField() -> some View {
        modifier(FieldStyle())
    }
}

struct AppButtonStyle: ButtonStyle {
    enum Kind { case primary, soft, ghost }
    var kind: Kind = .primary

    func makeBody(configuration: Configuration) -> some View {
        let foreground: Color = {
            switch kind {
            case .primary: return Theme.on
            case .soft: return Theme.ink
            case .ghost: return Theme.mute
            }
        }()
        let background: Color = {
            switch kind {
            case .primary: return Theme.sage
            case .soft: return Theme.sageTint
            case .ghost: return .clear
            }
        }()

        return configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, kind == .ghost ? 12 : 20)
            .padding(.vertical, kind == .ghost ? 8 : 12)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == AppButtonStyle {
    static func app(_ kind: AppButtonStyle.Kind = .primary) -> AppButtonStyle {
        AppButtonStyle(kind: kind)
    }
}

// MARK: - Общие компоненты

/// Прокручиваемый экран с фоном и боковыми отступами.
struct Screen<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                content
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.bg.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Кот и реплика рядом.
struct Hello: View {
    var happy: Bool
    var title: String
    var subtitle: String? = nil
    var onCatTap: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 14) {
            if let onCatTap {
                Button(action: onCatTap) { CatView(happy: happy) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ещё слова поддержки")
            } else {
                CatView(happy: happy)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.mute)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
    }
}

struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .foregroundStyle(isOn ? Theme.ink : Theme.mute)
                .background(isOn ? Theme.sageTint : Color.clear, in: Capsule())
                .overlay(Capsule().stroke(isOn ? Theme.sage : Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Раскладка «с переносом строк» для чипов.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            usedWidth = max(usedWidth, x - spacing)
        }
        return CGSize(width: usedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct FieldLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.mute)
            .padding(.top, 14)
            .padding(.bottom, 5)
    }
}

// MARK: - Кот Мими (контуры из SVG прототипа, сетка 100×100)

private func pt(_ r: CGRect, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
    CGPoint(x: r.minX + x / 100 * r.width, y: r.minY + y / 100 * r.height)
}

private struct CatHead: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: pt(r, 20, 46))
        p.addLine(to: pt(r, 20, 16))
        p.addLine(to: pt(r, 42, 30))
        p.addQuadCurve(to: pt(r, 58, 30), control: pt(r, 50, 28))
        p.addLine(to: pt(r, 80, 16))
        p.addLine(to: pt(r, 80, 46))
        p.addQuadCurve(to: pt(r, 84, 62), control: pt(r, 84, 54))
        p.addCurve(to: pt(r, 50, 88), control1: pt(r, 84, 78), control2: pt(r, 68, 88))
        p.addCurve(to: pt(r, 16, 62), control1: pt(r, 32, 88), control2: pt(r, 16, 78))
        p.addQuadCurve(to: pt(r, 20, 46), control: pt(r, 16, 54))
        p.closeSubpath()
        return p
    }
}

private struct CatEyes: Shape {
    var happy: Bool

    func path(in r: CGRect) -> Path {
        var p = Path()
        if happy {
            p.move(to: pt(r, 34, 56))
            p.addQuadCurve(to: pt(r, 42, 56), control: pt(r, 38, 51))
            p.move(to: pt(r, 58, 56))
            p.addQuadCurve(to: pt(r, 66, 56), control: pt(r, 62, 51))
        } else {
            let radius = 2.6 / 100 * r.width
            for cx in [CGFloat(38), CGFloat(62)] {
                let c = pt(r, cx, 56)
                p.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
            }
        }
        return p
    }
}

private struct CatNose: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: pt(r, 47, 65))
        p.addLine(to: pt(r, 53, 65))
        p.addLine(to: pt(r, 50, 68))
        p.closeSubpath()
        return p
    }
}

private struct CatWhiskers: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        // рот
        p.move(to: pt(r, 50, 68))
        p.addQuadCurve(to: pt(r, 43, 71), control: pt(r, 47, 73))
        p.move(to: pt(r, 50, 68))
        p.addQuadCurve(to: pt(r, 57, 71), control: pt(r, 53, 73))
        // усы
        p.move(to: pt(r, 12, 64)); p.addLine(to: pt(r, 24, 65))
        p.move(to: pt(r, 12, 72)); p.addLine(to: pt(r, 24, 69))
        p.move(to: pt(r, 88, 64)); p.addLine(to: pt(r, 76, 65))
        p.move(to: pt(r, 88, 72)); p.addLine(to: pt(r, 76, 69))
        return p
    }
}

struct CatView: View {
    var happy: Bool
    var size: CGFloat = 64

    var body: some View {
        let main = StrokeStyle(lineWidth: size * 0.024, lineCap: .round, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: size * 0.018, lineCap: .round, lineJoin: .round)
        ZStack {
            CatHead().fill(Theme.roseTint)
            CatHead().stroke(Theme.ink, style: main)
            if happy {
                CatEyes(happy: true).stroke(Theme.ink, style: main)
            } else {
                CatEyes(happy: false).fill(Theme.ink)
            }
            CatNose().fill(Theme.rose)
            CatNose().stroke(Theme.rose, style: main)
            CatWhiskers().stroke(Theme.ink.opacity(0.6), style: thin)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
