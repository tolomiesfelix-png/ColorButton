import Foundation
import SwiftUI

/// Форматирование для интерфейса — всё по-русски.
enum Fmt {
    static let ru = Locale(identifier: "ru_RU")

    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = format
        return f
    }

    private static let timeF = make("HH:mm")
    private static let dayMonthF = make("d MMMM")
    private static let shortDayF = make("d MMM")
    private static let weekdayF = make("EEEE")
    private static let shortWeekdayF = make("EE")
    private static let fullF = make("EEEE, d MMMM")
    private static let dateF = make("dd.MM.yyyy")

    /// «08:30»
    static func time(_ d: Date?) -> String { d.map { timeF.string(from: $0) } ?? "—" }
    /// «08:00–12:00»
    static func range(_ s: Date?, _ e: Date?) -> String {
        guard let s else { return "Когда получится" }
        guard let e else { return time(s) }
        return "\(time(s))–\(time(e))"
    }
    /// «11 декабря»
    static func dayMonth(_ d: Date) -> String { dayMonthF.string(from: d) }
    /// «11 дек»
    static func shortDay(_ d: Date) -> String { shortDayF.string(from: d) }
    /// «Четверг, 11 декабря»
    static func full(_ d: Date) -> String { fullF.string(from: d).capitalizedFirst }
    /// «Чт»
    static func shortWeekday(_ d: Date) -> String { shortWeekdayF.string(from: d).capitalizedFirst }
    /// «11.12.2026»
    static func date(_ d: Date) -> String { dateF.string(from: d) }

    /// «Сегодня» / «Завтра» / «Вчера» / «Четверг, 11 декабря»
    static func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Сегодня" }
        if cal.isDateInTomorrow(d) { return "Завтра" }
        if cal.isDateInYesterday(d) { return "Вчера" }
        return full(d)
    }

    /// «4 ч 20 мин», «45 мин», «0 мин»
    static func minutes(_ m: Int) -> String {
        let h = m / 60, r = m % 60
        if h == 0 { return "\(r) мин" }
        if r == 0 { return "\(h) ч" }
        return "\(h) ч \(r) мин"
    }

    /// «01:12:05» или «12:05» — для таймера
    static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    private static let rubF: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "\u{00A0}"
        f.maximumFractionDigits = 0
        return f
    }()

    /// «22 500 ₽»
    static func rub(_ v: Int) -> String { (rubF.string(from: NSNumber(value: v)) ?? "\(v)") + "\u{00A0}₽" }

    /// Склонение: plural(5, "смена", "смены", "смен") → «смен»
    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let n10 = abs(n) % 10, n100 = abs(n) % 100
        if n10 == 1 && n100 != 11 { return one }
        if (2...4).contains(n10) && !(12...14).contains(n100) { return few }
        return many
    }

    /// «12 смен», «1 раз», «3 встречи» — для единицы дела.
    /// Для известных слов склоняем, для остальных пишем «12 × слово».
    static func units(_ n: Int, _ unit: String) -> String {
        let u = unit.lowercased()
        if let forms = knownUnits[u] { return "\(n) \(plural(n, forms.0, forms.1, forms.2))" }
        return "\(n) × \(unit)"
    }

    private static let knownUnits: [String: (String, String, String)] = [
        "раз": ("раз", "раза", "раз"),
        "смена": ("смена", "смены", "смен"),
        "встреча": ("встреча", "встречи", "встреч"),
        "заказ": ("заказ", "заказа", "заказов"),
        "выход": ("выход", "выхода", "выходов"),
        "занятие": ("занятие", "занятия", "занятий"),
        "день": ("день", "дня", "дней"),
        "визит": ("визит", "визита", "визитов"),
        "поездка": ("поездка", "поездки", "поездок"),
        "доставка": ("доставка", "доставки", "доставок"),
        "урок": ("урок", "урока", "уроков"),
        "тренировка": ("тренировка", "тренировки", "тренировок"),
    ]

    /// «7 дней»
    static func days(_ n: Int) -> String { "\(n) \(plural(n, "день", "дня", "дней"))" }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Date {
    /// Тот же день, указанное время.
    func at(hour: Int, minute: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: self) ?? self
    }
    /// Совместить день из self и время из `time`.
    func withTime(of time: Date) -> Date {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return at(hour: c.hour ?? 0, minute: c.minute ?? 0)
    }
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    func adding(days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: self) ?? self }
    func adding(minutes: Int) -> Date { addingTimeInterval(Double(minutes) * 60) }
    /// Округлить вниз до 5 минут.
    var roundedTo5: Date {
        let c = Calendar.current.dateComponents([.hour, .minute], from: self)
        return at(hour: c.hour ?? 0, minute: ((c.minute ?? 0) / 5) * 5)
    }
}

/// Цвета разделов — одни и те же во всём приложении.
enum Palette {
    static let accent = Color.indigo
    static let deal = Color.orange
    static let book = Color.green
    static let unexpected = Color.purple
    static let simple = Color.blue
    static let free = Color.gray

    static func color(for item: PlanItem) -> Color {
        if item.unexpected { return unexpected }
        switch item.refKind {
        case .deal: return deal
        case .book: return book
        case .simple: return simple
        }
    }
}
