import Foundation

// MARK: - Вспомогательное для вкладки «День»

/// Ссылка на пункт плана — для `.sheet(item:)`.
struct DayItemRef: Identifiable, Hashable {
    let id: UUID
}

/// Список пунктов для листа «Не помещается».
struct DayIDList: Identifiable {
    let id = UUID()
    let ids: [UUID]
}

/// Снимок идущего таймера — для `.sheet(item:)`.
struct DayTimerSnapshot: Identifiable {
    let id = UUID()
    let timer: RunningTimer
}

/// Расчёты времени для форм дня.
enum DayTime {
    /// Ближайшие ровные полчаса для сегодняшнего дня, 09:00 — для остальных.
    static func defaultStart(for day: Date, now: Date = Date()) -> Date {
        let cal = Calendar.current
        let d = cal.startOfDay(for: day)
        guard cal.isDate(day, inSameDayAs: now) else { return d.at(hour: 9) }
        let c = cal.dateComponents([.hour, .minute], from: now)
        let h = c.hour ?? 0
        let m = c.minute ?? 0
        if m == 0 { return d.at(hour: h) }
        if m <= 30 { return d.at(hour: h, minute: 30) }
        if h >= 23 { return d.at(hour: 23, minute: 30) }
        return d.at(hour: h + 1)
    }

    /// Переносит часы и минуты на нужный день. Если конец раньше начала — значит, после полуночи.
    static func normalized(day: Date, start: Date, end: Date) -> (start: Date, end: Date) {
        let d = Calendar.current.startOfDay(for: day)
        let s = d.withTime(of: start)
        var e = d.withTime(of: end)
        if e < s { e = e.adding(days: 1) }
        return (s, e)
    }

    static func minutesBetween(_ a: Date, _ b: Date) -> Int {
        max(0, Int((b.timeIntervalSince(a) / 60).rounded()))
    }
}

/// Тексты для пунктов плана.
enum DayText {
    /// «08:00–12:00» или «план 08:00–12:00 · факт 08:00–11:00».
    static func timeLine(_ item: PlanItem) -> String {
        var parts: [String] = []
        if item.status == .done, let ps = item.plannedStart, let fs = item.actualStart,
           ps != fs || item.plannedEnd != item.actualEnd {
            parts.append("план \(Fmt.range(ps, item.plannedEnd)) · факт \(Fmt.range(fs, item.actualEnd))")
        } else if item.shownStart != nil {
            parts.append(Fmt.range(item.shownStart, item.shownEnd))
        } else {
            parts.append("Когда получится")
        }
        if item.status == .skipped { parts.append("пропущено") }
        return parts.joined(separator: " · ")
    }

    /// «Гибкое время · из дел · переносов: 2».
    static func details(_ item: PlanItem) -> String {
        var p: [String] = [item.timeKind.title]
        switch item.refKind {
        case .deal: p.append("из дел")
        case .book: p.append("из книг")
        case .simple: p.append("простой пункт")
        }
        if item.unexpected { p.append("неожиданное") }
        if item.moveCount > 0 { p.append("переносов: \(item.moveCount)") }
        return p.joined(separator: " · ")
    }
}

extension AppStore {
    /// Неотмеченные пункты дня.
    func dayOpenItems(on day: Date) -> [PlanItem] {
        items(on: day).filter { $0.isOpen }
    }

    /// Сделанное вне плана (через таймер «Неожиданное» или «Было, но не записал»).
    func dayUnexpectedDone(on day: Date) -> [PlanItem] {
        items(on: day).filter { $0.status == .done && $0.unexpected }
    }

    /// Перенести пункт в «Когда получится» того же дня.
    func dayMakeAnytime(_ id: UUID) {
        guard let i = data.planItems.firstIndex(where: { $0.id == id }) else { return }
        data.planItems[i].timeKind = .anytime
        data.planItems[i].plannedStart = nil
        data.planItems[i].plannedEnd = nil
        data.planItems[i].moveCount += 1
    }

    /// Жёсткое / гибкое время у пункта с временем.
    func daySetFixed(_ id: UUID, _ fixed: Bool) {
        guard let i = data.planItems.firstIndex(where: { $0.id == id }),
              data.planItems[i].plannedStart != nil else { return }
        data.planItems[i].timeKind = fixed ? .fixed : .flexible
    }

    /// Показывать ли кнопку «Закрыть день»: есть открытые пункты и (день прошёл,
    /// или сегодня после 18:00, или все пункты с временем уже позади).
    func dayCanClose(_ day: Date, now: Date = Date()) -> Bool {
        let cal = Calendar.current
        let d = cal.startOfDay(for: day)
        let today = cal.startOfDay(for: now)
        guard !isClosed(d), !dayOpenItems(on: d).isEmpty else { return false }
        if d < today { return true }
        if d > today { return false }
        if cal.component(.hour, from: now) >= 18 { return true }
        let timed = timedItems(on: d)
        guard !timed.isEmpty else { return false }
        return timed.allSatisfy { ($0.shownEnd ?? $0.shownStart ?? Date.distantFuture) <= now }
    }
}
