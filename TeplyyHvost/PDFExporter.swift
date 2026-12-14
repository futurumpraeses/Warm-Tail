import UIKit

/// Собирает PDF с записями дневника (например, чтобы показать врачу или психотерапевту).
enum PDFExporter {
    static func makePDF(entries: [DiaryEntry], periodTitle: String) throws -> URL {
        let text = NSMutableAttributedString()

        func add(_ string: String, font: UIFont, color: UIColor = .black, spacingAfter: CGFloat = 4) {
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = spacingAfter
            text.append(NSAttributedString(string: string + "\n", attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: style
            ]))
        }

        let gray = UIColor.darkGray
        add("Дневник мыслей", font: .systemFont(ofSize: 22, weight: .semibold), spacingAfter: 2)
        add(periodTitle, font: .systemFont(ofSize: 13), color: gray, spacingAfter: 2)
        add("Записей: \(entries.count). Сформировано \(Day.stamp(Date())).",
            font: .systemFont(ofSize: 11), color: gray, spacingAfter: 18)

        // Для врача удобнее читать от старых записей к новым
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            add(Day.stamp(entry.date), font: .systemFont(ofSize: 14, weight: .semibold), spacingAfter: 3)

            for delta in entry.deltas {
                add("\(delta.label): \(delta.from) → \(delta.to)", font: .systemFont(ofSize: 11), color: gray, spacingAfter: 3)
            }
            for row in entry.rows {
                add(row.label, font: .systemFont(ofSize: 10, weight: .medium), color: gray, spacingAfter: 0)
                if !row.text.isEmpty {
                    add(row.text, font: .systemFont(ofSize: 12), spacingAfter: row.number == nil ? 6 : 1)
                }
                if let n = row.number {
                    add("\(row.unit): \(n)", font: .systemFont(ofSize: 11), color: gray, spacingAfter: 6)
                }
            }
            add(" ", font: .systemFont(ofSize: 8), spacingAfter: 10)
        }

        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4
        let renderer = UIPrintPageRenderer()
        let formatter = UISimpleTextPrintFormatter(attributedText: text)
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        renderer.setValue(pageRect, forKey: "paperRect")
        renderer.setValue(pageRect.insetBy(dx: 40, dy: 48), forKey: "printableRect")

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, pageRect, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        let bounds = UIGraphicsGetPDFContextBounds()
        for page in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: bounds)
        }
        UIGraphicsEndPDFContext()

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Teplyj-hvost-dnevnik-\(Day.key()).pdf")
        try (data as Data).write(to: url, options: .atomic)
        return url
    }
}
