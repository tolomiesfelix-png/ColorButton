import Foundation
import Observation

/// Единое хранилище приложения. Все экраны работают только через него.
/// Данные сохраняются в Documents/data.json после каждого изменения.
@Observable
final class AppStore {
    var data: AppData {
        didSet { save() }
    }

    /// Ошибка при загрузке (файл повреждён) — показать пользователю.
    var loadWarning: String? = nil

    private let fileURL: URL
    private var isLoading = false

    init(inMemory: Bool = false) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("data.json")
        data = AppData()
        if !inMemory { load() }
    }

    // MARK: - Сохранение

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let raw = try Data(contentsOf: fileURL)
            data = try JSONCoding.decoder.decode(AppData.self, from: raw)
        } catch {
            // Не затираем повреждённый файл — откладываем его копию.
            let stamp = Int(Date().timeIntervalSince1970)
            let broken = fileURL.deletingLastPathComponent().appendingPathComponent("data-broken-\(stamp).json")
            try? FileManager.default.copyItem(at: fileURL, to: broken)
            loadWarning = "Не удалось прочитать сохранённые данные. Копия файла сохранена как \(broken.lastPathComponent)."
        }
    }

    private func save() {
        guard !isLoading else { return }
        do {
            let raw = try JSONCoding.encoder.encode(data)
            try raw.write(to: fileURL, options: [.atomic])
        } catch {
            print("Save error: \(error)")
        }
    }

    private var cal: Calendar { Calendar.current }

    // MARK: - Дела

    var activeDeals: [Deal] {
        data.deals.filter { $0.isActive }.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    var finishedDeals: [Deal] {
        data.deals.filter { !$0.isActive }
            .sorted { ($0.periods.last?.end ?? .distantPast) > ($1.periods.last?.end ?? .distantPast) }
    }

    func deal(_ id: UUID?) -> Deal? {
        guard let id else { return nil }
        return data.deals.first { $0.id == id }
    }

    func findDeal(title: String) -> Deal? {
        let key = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return data.deals.first { $0.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) == key }
    }

    @discardableResult
    func addDeal(title: String, tags: [String] = [], unexpected: Bool = false, unit: String = "раз", start: Date = Date()) -> Deal {
        let deal = Deal(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                        tags: tags, unexpected: unexpected,
                        unit: unit.trimmingCharacters(in: .whitespaces).isEmpty ? "раз" : unit,
                        periods: [DealPeriod(start: start)])
        data.deals.append(deal)
        return deal
    }

    func updateDeal(_ deal: Deal) {
        guard let i = data.deals.firstIndex(where: { $0.id == deal.id }) else { return }
        data.deals[i] = deal
    }

    func finishDeal(_ id: UUID, on date: Date = Date()) {
        guard let i = data.deals.firstIndex(where: { $0.id == id }),
              let last = data.deals[i].periods.indices.last,
              data.deals[i].periods[last].end == nil else { return }
        data.deals[i].periods[last].end = date
    }

    func resumeDeal(_ id: UUID, on date: Date = Date()) {
        guard let i = data.deals.firstIndex(where: { $0.id == id }), !data.deals[i].isActive else { return }
        data.deals[i].periods.append(DealPeriod(start: date))
    }

    func deleteDeal(_ id: UUID) {
        data.deals.removeAll { $0.id == id }
        data.entries.removeAll { $0.dealId == id }
    }

    /// Записи дела, по периоду (nil — все, вкладка «Общее»). Новые сверху.
    func entries(dealId: UUID, period: DealPeriod? = nil) -> [DealEntry] {
        data.entries
            .filter { $0.dealId == dealId && (period == nil || period!.contains($0.date)) }
            .sorted { $0.date > $1.date }
    }

    @discardableResult
    func addVisit(dealId: UUID, start: Date, end: Date?, note: String = "", planItemId: UUID? = nil) -> DealEntry {
        let e = DealEntry(dealId: dealId, kind: .visit, date: start, start: start, end: end, note: note, planItemId: planItemId)
        data.entries.append(e)
        return e
    }

    @discardableResult
    func addMoney(dealId: UUID, date: Date, amount: Int, income: Bool, note: String = "") -> DealEntry {
        let e = DealEntry(dealId: dealId, kind: .money, date: date, amount: abs(amount), income: income, note: note)
        data.entries.append(e)
        return e
    }

    func updateEntry(_ entry: DealEntry) {
        guard let i = data.entries.firstIndex(where: { $0.id == entry.id }) else { return }
        data.entries[i] = entry
    }

    func deleteEntry(_ id: UUID) {
        data.entries.removeAll { $0.id == id }
    }

    /// Статистика дела по периоду (nil — «Общее», все периоды вместе).
    func stats(dealId: UUID, period: DealPeriod? = nil) -> DealStats {
        let list = entries(dealId: dealId, period: period).sorted { $0.date < $1.date }
        var s = DealStats()
        var sinceLast = 0
        var first: Date? = nil
        var last: Date? = nil
        for e in list {
            switch e.kind {
            case .visit:
                s.visits += 1
                s.minutes += e.minutes
                sinceLast += 1
                if first == nil { first = e.date }
                last = e.date
            case .money:
                if e.income {
                    s.income += e.amount
                    s.payouts.append(Payout(id: e.id, date: e.date, amount: e.amount, visits: sinceLast,
                                            firstVisit: first, lastVisit: last))
                    sinceLast = 0; first = nil; last = nil
                } else {
                    s.expense += e.amount
                }
            }
        }
        s.unpaid = sinceLast
        s.payouts.reverse() // новые сверху
        return s
    }

    /// Все теги, которые уже встречались (для подсказок).
    var allTags: [String] {
        Array(Set(data.deals.flatMap { $0.tags })).sorted()
    }

    // MARK: - Книги

    func book(_ id: UUID?) -> Book? {
        guard let id else { return nil }
        return data.books.first { $0.id == id }
    }

    func books(status: BookStatus? = nil, in collectionId: UUID? = nil) -> [Book] {
        var list = data.books
        if let status { list = list.filter { $0.status == status } }
        if let collectionId, let col = data.collections.first(where: { $0.id == collectionId }) {
            let ids = Set(col.bookIds)
            list = list.filter { ids.contains($0.id) }
        }
        return list.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    var readingBooks: [Book] { books(status: .reading) }

    @discardableResult
    func addBook(title: String, author: String = "", status: BookStatus = .want, collectionIds: [UUID] = []) -> Book {
        let b = Book(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                     author: author.trimmingCharacters(in: .whitespacesAndNewlines), status: status)
        data.books.append(b)
        for cid in collectionIds { addBook(b.id, toCollection: cid) }
        return b
    }

    func updateBook(_ book: Book) {
        guard let i = data.books.firstIndex(where: { $0.id == book.id }) else { return }
        data.books[i] = book
    }

    func setStatus(_ status: BookStatus, bookId: UUID) {
        guard let i = data.books.firstIndex(where: { $0.id == bookId }) else { return }
        data.books[i].status = status
    }

    func deleteBook(_ id: UUID) {
        data.books.removeAll { $0.id == id }
        data.notes.removeAll { $0.bookId == id }
        data.sessions.removeAll { $0.bookId == id }
        for i in data.collections.indices { data.collections[i].bookIds.removeAll { $0 == id } }
    }

    func stats(bookId: UUID) -> BookStats {
        let list = data.sessions.filter { $0.bookId == bookId }
        let days = Set(list.map { cal.startOfDay(for: $0.start) })
        return BookStats(readingDays: days.count, minutes: list.reduce(0) { $0 + $1.minutes })
    }

    /// Чтения книги, новые сверху.
    func sessions(bookId: UUID) -> [ReadingSession] {
        data.sessions.filter { $0.bookId == bookId }.sorted { $0.start > $1.start }
    }

    @discardableResult
    func addSession(bookId: UUID, start: Date, end: Date, planItemId: UUID? = nil) -> ReadingSession {
        let s = ReadingSession(bookId: bookId, start: start, end: end, planItemId: planItemId)
        data.sessions.append(s)
        if let i = data.books.firstIndex(where: { $0.id == bookId }), data.books[i].status == .want {
            data.books[i].status = .reading
        }
        return s
    }

    func deleteSession(_ id: UUID) {
        data.sessions.removeAll { $0.id == id }
    }

    // Подборки

    var collections: [BookCollection] {
        data.collections.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    func collectionsContaining(_ bookId: UUID) -> [BookCollection] {
        collections.filter { $0.bookIds.contains(bookId) }
    }

    @discardableResult
    func addCollection(name: String) -> BookCollection {
        let c = BookCollection(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        data.collections.append(c)
        return c
    }

    func renameCollection(_ id: UUID, to name: String) {
        guard let i = data.collections.firstIndex(where: { $0.id == id }) else { return }
        data.collections[i].name = name
    }

    func deleteCollection(_ id: UUID) {
        data.collections.removeAll { $0.id == id }
    }

    func addBook(_ bookId: UUID, toCollection cid: UUID) {
        guard let i = data.collections.firstIndex(where: { $0.id == cid }),
              !data.collections[i].bookIds.contains(bookId) else { return }
        data.collections[i].bookIds.append(bookId)
    }

    func removeBook(_ bookId: UUID, fromCollection cid: UUID) {
        guard let i = data.collections.firstIndex(where: { $0.id == cid }) else { return }
        data.collections[i].bookIds.removeAll { $0 == bookId }
    }

    // Заметки

    func notes(bookId: UUID) -> [BookNote] {
        data.notes.filter { $0.bookId == bookId }.sorted { $0.date > $1.date }
    }

    func addNote(bookId: UUID, text: String, isQuote: Bool) {
        data.notes.append(BookNote(bookId: bookId, text: text, isQuote: isQuote))
    }

    func deleteNote(_ id: UUID) {
        data.notes.removeAll { $0.id == id }
    }

    // MARK: - План дня

    func planItem(_ id: UUID?) -> PlanItem? {
        guard let id else { return nil }
        return data.planItems.first { $0.id == id }
    }

    /// Пункты дня: сначала с временем (по началу), потом «когда получится».
    func items(on day: Date) -> [PlanItem] {
        let d = cal.startOfDay(for: day)
        return data.planItems.filter { $0.day == d }.sorted { a, b in
            switch (a.shownStart, b.shownStart) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.createdAt < b.createdAt
            }
        }
    }

    func timedItems(on day: Date) -> [PlanItem] { items(on: day).filter { $0.shownStart != nil } }
    func anytimeItems(on day: Date) -> [PlanItem] { items(on: day).filter { $0.shownStart == nil } }

    @discardableResult
    func addPlanItem(day: Date, title: String, refKind: PlanRefKind = .simple, refId: UUID? = nil,
                     timeKind: TimeKind = .flexible, start: Date? = nil, end: Date? = nil) -> PlanItem {
        let kind: TimeKind = (start == nil) ? .anytime : timeKind
        let item = PlanItem(day: day, title: title, refKind: refKind, refId: refId, timeKind: kind,
                            plannedStart: kind == .anytime ? nil : start,
                            plannedEnd: kind == .anytime ? nil : end)
        data.planItems.append(item)
        return item
    }

    func updatePlanItem(_ item: PlanItem) {
        guard let i = data.planItems.firstIndex(where: { $0.id == item.id }) else { return }
        data.planItems[i] = item
    }

    func deletePlanItem(_ id: UUID) {
        removeLinkedRecords(planItemId: id)
        data.planItems.removeAll { $0.id == id }
    }

    /// «Готово» с фактическим временем. Для дела — +1 выход, для книги — чтение.
    func complete(_ id: UUID, start: Date?, end: Date?) {
        guard let i = data.planItems.firstIndex(where: { $0.id == id }) else { return }
        removeLinkedRecords(planItemId: id)
        let s = start ?? data.planItems[i].plannedStart
        let e = end ?? data.planItems[i].plannedEnd
        data.planItems[i].status = .done
        data.planItems[i].actualStart = s
        data.planItems[i].actualEnd = e
        let item = data.planItems[i]
        switch item.refKind {
        case .deal:
            if let did = item.refId, deal(did) != nil {
                addVisit(dealId: did, start: s ?? item.day, end: e, planItemId: id)
            }
        case .book:
            if let bid = item.refId, book(bid) != nil, let s, let e, e > s {
                addSession(bookId: bid, start: s, end: e, planItemId: id)
            }
        case .simple:
            break
        }
    }

    /// «Готово как в плане» — одно нажатие.
    func completeAsPlanned(_ id: UUID) {
        guard let item = planItem(id) else { return }
        complete(id, start: item.plannedStart, end: item.plannedEnd)
    }

    /// Вернуть пункт в «запланировано» (отменить «Готово» или «Пропустил»).
    func reopen(_ id: UUID) {
        guard let i = data.planItems.firstIndex(where: { $0.id == id }) else { return }
        removeLinkedRecords(planItemId: id)
        data.planItems[i].status = .planned
        data.planItems[i].actualStart = nil
        data.planItems[i].actualEnd = nil
    }

    func skip(_ id: UUID) {
        guard let i = data.planItems.firstIndex(where: { $0.id == id }) else { return }
        removeLinkedRecords(planItemId: id)
        data.planItems[i].status = .skipped
    }

    /// На завтра: пункт переезжает на следующий день как «когда получится».
    func moveToTomorrow(_ id: UUID) {
        guard let i = data.planItems.firstIndex(where: { $0.id == id }) else { return }
        let next = cal.date(byAdding: .day, value: 1, to: data.planItems[i].day)!
        data.planItems[i].day = cal.startOfDay(for: next)
        data.planItems[i].timeKind = .anytime
        data.planItems[i].plannedStart = nil
        data.planItems[i].plannedEnd = nil
        data.planItems[i].status = .planned
        data.planItems[i].moveCount += 1
    }

    /// Перенести пункт на новое время в тот же день.
    /// shiftOthers — сдвинуть гибкие пункты ниже, на которые он налезает.
    /// Возвращает пункты, которые не поместились в день (решает пользователь).
    @discardableResult
    func move(_ id: UUID, toStart newStart: Date, shiftOthers: Bool) -> [PlanItem] {
        guard let i = data.planItems.firstIndex(where: { $0.id == id }) else { return [] }
        let item = data.planItems[i]
        let duration = durationOf(item)
        data.planItems[i].plannedStart = newStart
        data.planItems[i].plannedEnd = newStart.addingTimeInterval(duration)
        if data.planItems[i].timeKind == .anytime { data.planItems[i].timeKind = .flexible }
        data.planItems[i].moveCount += 1
        guard shiftOthers else { return [] }
        return pushDown(after: data.planItems[i].plannedEnd!, day: item.day, excluding: [id], from: newStart)
    }

    /// Сдвинуть указанные пункты подряд, начиная с момента `start`. Возвращает не поместившиеся.
    @discardableResult
    func shift(_ ids: [UUID], startingAt start: Date) -> [PlanItem] {
        var cursor = start
        var overflow: [PlanItem] = []
        let ordered = ids.compactMap { planItem($0) }.sorted { ($0.plannedStart ?? .distantPast) < ($1.plannedStart ?? .distantPast) }
        for item in ordered {
            guard let i = data.planItems.firstIndex(where: { $0.id == item.id }) else { continue }
            let d = durationOf(item)
            data.planItems[i].plannedStart = cursor
            data.planItems[i].plannedEnd = cursor.addingTimeInterval(d)
            data.planItems[i].moveCount += 1
            cursor = cursor.addingTimeInterval(d)
            if cursor > endOfDay(item.day) { overflow.append(data.planItems[i]) }
        }
        return overflow
    }

    /// Каскадный сдвиг вниз гибких открытых пунктов, которые налезают на занятое время.
    private func pushDown(after end: Date, day: Date, excluding: Set<UUID>, from: Date) -> [PlanItem] {
        var cursor = end
        var overflow: [PlanItem] = []
        let candidates = timedItems(on: day).filter {
            !excluding.contains($0.id) && $0.isOpen && $0.timeKind == .flexible && ($0.plannedStart ?? .distantPast) >= from
        }
        for item in candidates {
            guard let s = item.plannedStart, s < cursor,
                  let i = data.planItems.firstIndex(where: { $0.id == item.id }) else { continue }
            let d = durationOf(item)
            data.planItems[i].plannedStart = cursor
            data.planItems[i].plannedEnd = cursor.addingTimeInterval(d)
            data.planItems[i].moveCount += 1
            cursor = cursor.addingTimeInterval(d)
            if cursor > endOfDay(day) { overflow.append(data.planItems[i]) }
        }
        return overflow
    }

    /// Открытые гибкие пункты дня, которые пересекаются с отрезком [start, end].
    func overlapping(day: Date, start: Date, end: Date, excluding: UUID? = nil) -> [PlanItem] {
        timedItems(on: day).filter {
            $0.id != excluding && $0.isOpen && $0.timeKind != .fixed &&
            ($0.plannedStart ?? .distantFuture) < end && ($0.plannedEnd ?? $0.plannedStart ?? .distantPast) > start
        }
    }

    /// Пункты, которые пересекаются по времени с другими (для жёлтой подсветки).
    func conflicts(on day: Date) -> Set<UUID> {
        let list = timedItems(on: day).filter { $0.status != .skipped }
        var result = Set<UUID>()
        for a in list {
            for b in list where a.id != b.id {
                guard let as_ = a.shownStart, let ae = a.shownEnd ?? a.shownStart,
                      let bs = b.shownStart, let be = b.shownEnd ?? b.shownStart else { continue }
                if as_ < be && bs < ae { result.insert(a.id) }
            }
        }
        return result
    }

    /// Свободные промежутки дня между пунктами с временем (от первого до последнего пункта).
    func freeGaps(on day: Date, minMinutes: Int = 15) -> [(start: Date, end: Date)] {
        let list = timedItems(on: day).filter { $0.status != .skipped }
        var gaps: [(Date, Date)] = []
        var cursor: Date? = nil
        for item in list {
            guard let s = item.shownStart else { continue }
            let e = item.shownEnd ?? s
            if let c = cursor, s.timeIntervalSince(c) >= Double(minMinutes * 60) { gaps.append((c, s)) }
            cursor = max(cursor ?? e, e)
        }
        return gaps.map { (start: $0.0, end: $0.1) }
    }

    /// Пункт, который идёт сейчас (по плану), или ближайший следующий сегодня.
    func currentOrNext(now: Date = Date()) -> (item: PlanItem, isNow: Bool)? {
        let list = timedItems(on: now).filter { $0.isOpen }
        if let cur = list.first(where: { ($0.plannedStart ?? .distantFuture) <= now && ($0.plannedEnd ?? .distantPast) > now }) {
            return (cur, true)
        }
        if let next = list.first(where: { ($0.plannedStart ?? .distantPast) > now }) { return (next, false) }
        return nil
    }

    /// Добавить сделанное задним числом («+ Было, но не записал»).
    @discardableResult
    func addDoneItem(day: Date, title: String, refKind: PlanRefKind = .simple, refId: UUID? = nil,
                     start: Date?, end: Date?, unexpected: Bool = true) -> PlanItem {
        var item = PlanItem(day: day, title: title, refKind: refKind, refId: refId,
                            timeKind: start == nil ? .anytime : .flexible,
                            plannedStart: start, plannedEnd: end)
        item.unexpected = unexpected
        data.planItems.append(item)
        complete(item.id, start: start, end: end)
        return planItem(item.id) ?? item
    }

    private func removeLinkedRecords(planItemId: UUID) {
        data.entries.removeAll { $0.planItemId == planItemId }
        data.sessions.removeAll { $0.planItemId == planItemId }
    }

    private func durationOf(_ item: PlanItem) -> TimeInterval {
        if let s = item.plannedStart, let e = item.plannedEnd, e > s { return e.timeIntervalSince(s) }
        return 30 * 60
    }

    func endOfDay(_ day: Date) -> Date {
        cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: day))!.addingTimeInterval(-60)
    }

    // MARK: - Таймер (один на всё приложение)

    var timer: RunningTimer? { data.timer }

    func startTimer(refKind: PlanRefKind, refId: UUID?, title: String, planItemId: UUID? = nil, unexpected: Bool = false) {
        data.timer = RunningTimer(refKind: refKind, refId: refId, title: title, start: Date(),
                                  planItemId: planItemId, unexpected: unexpected)
    }

    func cancelTimer() { data.timer = nil }

    /// «Стоп». Закрывает пункт плана (если таймер из плана) или создаёт сделанный пункт в сегодняшнем дне.
    /// Возвращает id закрытого пункта.
    @discardableResult
    func stopTimer(start: Date? = nil, end: Date? = nil) -> UUID? {
        guard let t = data.timer else { return nil }
        let s = start ?? t.start
        let e = end ?? Date()
        data.timer = nil
        if let pid = t.planItemId, planItem(pid) != nil {
            complete(pid, start: s, end: e)
            return pid
        }
        let item = addDoneItem(day: s, title: t.title, refKind: t.refKind, refId: t.refId,
                               start: s, end: e, unexpected: t.unexpected)
        return item.id
    }

    // MARK: - Закрытие дня

    func isClosed(_ day: Date) -> Bool {
        data.closedDays.contains(cal.startOfDay(for: day))
    }

    func closeDay(_ day: Date) {
        let d = cal.startOfDay(for: day)
        if !data.closedDays.contains(d) { data.closedDays.append(d) }
    }

    func reopenDay(_ day: Date) {
        let d = cal.startOfDay(for: day)
        data.closedDays.removeAll { $0 == d }
    }

    /// Прошедшие дни, где остались неотмеченные пункты и день не закрыт.
    func unclosedPastDays(now: Date = Date()) -> [Date] {
        let today = cal.startOfDay(for: now)
        let days = Set(data.planItems.filter { $0.isOpen && $0.day < today }.map { $0.day })
        return days.filter { !isClosed($0) }.sorted()
    }

    struct DaySummary { var done: Int; var total: Int; var skipped: Int; var freeMinutes: Int; var workedMinutes: Int }

    func summary(of day: Date) -> DaySummary {
        let list = items(on: day)
        let done = list.filter { $0.status == .done }
        let worked = done.reduce(0) { acc, it in
            guard let s = it.actualStart ?? it.plannedStart, let e = it.actualEnd ?? it.plannedEnd, e > s else { return acc }
            return acc + Int(e.timeIntervalSince(s) / 60)
        }
        let free = freeGaps(on: day).reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) }
        return DaySummary(done: done.count, total: list.count,
                          skipped: list.filter { $0.status == .skipped }.count,
                          freeMinutes: free, workedMinutes: worked)
    }

    // MARK: - Импорт и экспорт

    func exportData() throws -> Data {
        try JSONCoding.encoder.encode(data)
    }

    /// Пишет полную выгрузку во временный файл и возвращает его адрес (для «Поделиться»).
    func exportFileURL() throws -> URL {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HH-mm"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("planner-\(f.string(from: Date())).json")
        try exportData().write(to: url, options: [.atomic])
        return url
    }

    struct ImportLine: Identifiable, Hashable {
        let id = UUID()
        var text: String
        var isNew: Bool
    }

    struct ImportPreview {
        var incoming: AppData
        var lines: [ImportLine]
        var summary: String
    }

    /// Разбирает файл и готовит предпросмотр: что добавится, что уже есть.
    /// Книги распознаются по названию+автору, дела — по названию, подборки — по имени.
    func makeImportPreview(_ raw: Data) throws -> ImportPreview {
        var inc = try JSONCoding.decoder.decode(AppData.self, from: raw)
        var lines: [ImportLine] = []
        var dealMap: [UUID: UUID] = [:]
        var bookMap: [UUID: UUID] = [:]
        var newDeals = 0, newBooks = 0, newCols = 0

        for d in inc.deals {
            if let ex = data.deals.first(where: { $0.id == d.id }) ?? findDeal(title: d.title) {
                dealMap[d.id] = ex.id
                lines.append(ImportLine(text: "Дело «\(d.title)» — уже есть", isNew: false))
            } else {
                newDeals += 1
                lines.append(ImportLine(text: "Дело «\(d.title)» — новое", isNew: true))
            }
        }
        for b in inc.books {
            if let ex = data.books.first(where: { $0.id == b.id }) ?? data.books.first(where: { $0.matchKey == b.matchKey }) {
                bookMap[b.id] = ex.id
                lines.append(ImportLine(text: "«\(b.title)» — уже есть, будет подключена", isNew: false))
            } else {
                newBooks += 1
                lines.append(ImportLine(text: "Книга «\(b.title)»\(b.author.isEmpty ? "" : " — \(b.author)") — новая", isNew: true))
            }
        }
        for c in inc.collections {
            let exists = data.collections.contains { $0.id == c.id || $0.name.lowercased() == c.name.lowercased() }
            if !exists { newCols += 1 }
            lines.append(ImportLine(text: "Подборка «\(c.name)» — \(exists ? "уже есть, книги добавятся" : "новая")", isNew: !exists))
        }

        // Переназначаем ссылки на уже существующие дела и книги.
        inc.deals = inc.deals.filter { dealMap[$0.id] == nil }
        inc.books = inc.books.filter { bookMap[$0.id] == nil }
        for i in inc.entries.indices { if let m = dealMap[inc.entries[i].dealId] { inc.entries[i].dealId = m } }
        for i in inc.notes.indices { if let m = bookMap[inc.notes[i].bookId] { inc.notes[i].bookId = m } }
        for i in inc.sessions.indices { if let m = bookMap[inc.sessions[i].bookId] { inc.sessions[i].bookId = m } }
        for i in inc.collections.indices { inc.collections[i].bookIds = inc.collections[i].bookIds.map { bookMap[$0] ?? $0 } }
        for i in inc.planItems.indices {
            if let r = inc.planItems[i].refId { inc.planItems[i].refId = dealMap[r] ?? bookMap[r] ?? r }
        }
        // Уже существующие записи (по id) не дублируем.
        let eIds = Set(data.entries.map { $0.id }), nIds = Set(data.notes.map { $0.id })
        let sIds = Set(data.sessions.map { $0.id }), pIds = Set(data.planItems.map { $0.id })
        inc.entries.removeAll { eIds.contains($0.id) }
        inc.notes.removeAll { nIds.contains($0.id) }
        inc.sessions.removeAll { sIds.contains($0.id) }
        inc.planItems.removeAll { pIds.contains($0.id) }

        if !inc.entries.isEmpty { lines.append(ImportLine(text: "Записей по делам: \(inc.entries.count)", isNew: true)) }
        if !inc.notes.isEmpty { lines.append(ImportLine(text: "Заметок к книгам: \(inc.notes.count)", isNew: true)) }
        if !inc.sessions.isEmpty { lines.append(ImportLine(text: "Чтений: \(inc.sessions.count)", isNew: true)) }
        if !inc.planItems.isEmpty { lines.append(ImportLine(text: "Пунктов плана: \(inc.planItems.count)", isNew: true)) }

        var parts: [String] = []
        if newBooks > 0 { parts.append("книг: \(newBooks)") }
        if newCols > 0 { parts.append("подборок: \(newCols)") }
        if newDeals > 0 { parts.append("дел: \(newDeals)") }
        if !inc.planItems.isEmpty { parts.append("пунктов плана: \(inc.planItems.count)") }
        let summary = parts.isEmpty ? "Нового почти ничего — только связи и записи." : "Будет добавлено — " + parts.joined(separator: ", ")
        return ImportPreview(incoming: inc, lines: lines, summary: summary)
    }

    /// Применяет импорт: только добавляет, ничего не стирает.
    func applyImport(_ p: ImportPreview) {
        var d = data
        let inc = p.incoming
        d.deals.append(contentsOf: inc.deals)
        d.books.append(contentsOf: inc.books)
        for c in inc.collections {
            if let i = d.collections.firstIndex(where: { $0.id == c.id || $0.name.lowercased() == c.name.lowercased() }) {
                for b in c.bookIds where !d.collections[i].bookIds.contains(b) { d.collections[i].bookIds.append(b) }
            } else {
                d.collections.append(c)
            }
        }
        d.entries.append(contentsOf: inc.entries)
        d.notes.append(contentsOf: inc.notes)
        d.sessions.append(contentsOf: inc.sessions)
        d.planItems.append(contentsOf: inc.planItems)
        data = d
    }

    /// Полная замена данных (восстановление из резервной копии).
    func replaceAll(with raw: Data) throws {
        data = try JSONCoding.decoder.decode(AppData.self, from: raw)
    }
}

// MARK: - JSON

enum JSONCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer()
            try c.encode(JSONCoding.isoOut.string(from: date))
        }
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            if let n = try? c.decode(Double.self) { return Date(timeIntervalSince1970: n) }
            let s = try c.decode(String.self)
            if let x = JSONCoding.isoFrac.date(from: s) ?? JSONCoding.isoPlain.date(from: s) { return x }
            for f in JSONCoding.fallbackFormats { if let x = f.date(from: s) { return x } }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Неизвестный формат даты: \(s)")
        }
        return d
    }()

    private static let isoOut: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = TimeZone.current
        return f
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    private static let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let fallbackFormats: [DateFormatter] = ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"].map {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = $0
        return f
    }
}
