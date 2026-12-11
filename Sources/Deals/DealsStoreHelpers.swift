import SwiftUI

// MARK: - Вспомогательное для «Дел» (и общие мелкие виды, которые используют «Книги»)

extension AppStore {
    /// Были ли у дела когда-нибудь полученные деньги (за все периоды).
    func dealHasIncome(_ dealId: UUID) -> Bool {
        data.entries.contains { $0.dealId == dealId && $0.kind == .money && $0.income }
    }

    /// Номер периода по порядку (1, 2, …).
    func dealPeriodNumber(_ period: DealPeriod, in deal: Deal) -> Int {
        (deal.periods.firstIndex(where: { $0.id == period.id }) ?? 0) + 1
    }
}

/// Значение для навигации к карточке дела.
struct DealRoute: Hashable {
    let id: UUID
}

/// Обёртка для `.sheet(item:)` — лист по конкретному делу.
struct DealSheetRef: Identifiable {
    let id = UUID()
    let dealId: UUID
}

enum DealText {
    /// «работа, снег , работа» → ["работа", "снег"]
    static func parseTags(_ text: String) -> [String] {
        var result: [String] = []
        for part in text.split(separator: ",") {
            let t = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty && !result.contains(t) { result.append(t) }
        }
        return result
    }

    /// Подпись периода: «Период 2 · с 3 дек» или «Период 1 · 3 ноя – 1 дек».
    static func periodLabel(number: Int, period: DealPeriod) -> String {
        if let end = period.end {
            return "Период \(number) · \(Fmt.shortDay(period.start)) – \(Fmt.shortDay(end))"
        }
        return "Период \(number) · с \(Fmt.shortDay(period.start))"
    }

    /// Только цифры из строки → число.
    static func amount(from text: String) -> Int? {
        let digits = text.filter { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 12 else { return nil }
        return Int(digits)
    }

    static let unitSuggestions = ["раз", "смена", "встреча", "заказ", "выход", "занятие"]
}

/// Капсула-ярлык.
struct DealChip: View {
    private let text: String
    private let color: Color

    init(text: String, color: Color = Palette.accent) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
            .foregroundStyle(color)
    }
}

/// Плитка статистики: подпись сверху, крупное значение снизу.
struct DealStatTile: View {
    private let title: String
    private let value: String

    init(title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }
}

/// Раскладка «в строку с переносом» — для ярлыков и подборок.
struct DealFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        let width = proposal.width ?? widest
        return CGSize(width: width.isFinite ? width : widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
