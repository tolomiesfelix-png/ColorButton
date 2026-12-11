import Foundation

// MARK: - Модель данных приложения
//
// Все типы Codable. Декодирование терпимое: отсутствующие поля получают значения
// по умолчанию — чтобы файлы, которые готовит Claude для импорта, могли быть короче.
// Формат файла описан в ColorButton/CLAUDE.md, раздел «Формат файла обмена».

// MARK: Перечисления

enum TimeKind: String, Codable, CaseIterable, Identifiable {
    case flexible   // гибкое время (по умолчанию)
    case fixed      // жёсткое время — не сдвигается автоматически
    case anytime    // «когда получится» — без времени
    var id: String { rawValue }
    var title: String {
        switch self {
        case .flexible: return "Гибкое время"
        case .fixed: return "Жёсткое время"
        case .anytime: return "Когда получится"
        }
    }
}

enum PlanStatus: String, Codable {
    case planned, done, skipped
}

enum PlanRefKind: String, Codable {
    case simple   // просто строка, нигде не считается
    case deal     // пункт из «Дел»
    case book     // пункт из «Книг»
}

enum BookStatus: String, Codable, CaseIterable, Identifiable {
    case want, reading, read, dropped
    var id: String { rawValue }
    var title: String {
        switch self {
        case .want: return "Хочу прочитать"
        case .reading: return "Читаю"
        case .read: return "Прочитал"
        case .dropped: return "Бросил"
        }
    }
    var shortTitle: String {
        switch self {
        case .want: return "Хочу"
        case .reading: return "Читаю"
        case .read: return "Прочитал"
        case .dropped: return "Бросил"
        }
    }
}

enum EntryKind: String, Codable {
    case visit   // «Выход» — +1 единица дела
    case money   // «Деньги» — получил или потратил
}

// MARK: Дела

struct DealPeriod: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var start: Date
    var end: Date? = nil

    init(id: UUID = UUID(), start: Date, end: Date? = nil) {
        self.id = id; self.start = start; self.end = end
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        start = try c.decodeIfPresent(Date.self, forKey: .start) ?? Date()
        end = try c.decodeIfPresent(Date.self, forKey: .end)
    }

    /// Попадает ли момент в период (конец периода — включительно до конца дня).
    func contains(_ date: Date) -> Bool {
        let cal = Calendar.current
        if date < cal.startOfDay(for: start) { return false }
        if let end, date >= cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: end))! { return false }
        return true
    }
}

struct Deal: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var tags: [String] = []
    var unexpected: Bool = false
    /// Как называть один раз: «раз», «смена», «встреча»…
    var unit: String = "раз"
    var periods: [DealPeriod] = []
    var createdAt: Date = Date()

    init(id: UUID = UUID(), title: String, tags: [String] = [], unexpected: Bool = false,
         unit: String = "раз", periods: [DealPeriod] = [], createdAt: Date = Date()) {
        self.id = id; self.title = title; self.tags = tags; self.unexpected = unexpected
        self.unit = unit; self.periods = periods; self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Без названия"
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        unexpected = try c.decodeIfPresent(Bool.self, forKey: .unexpected) ?? false
        let u = try c.decodeIfPresent(String.self, forKey: .unit) ?? "раз"
        unit = u.isEmpty ? "раз" : u
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        periods = try c.decodeIfPresent([DealPeriod].self, forKey: .periods) ?? []
        if periods.isEmpty { periods = [DealPeriod(start: createdAt)] }
    }

    /// Активное = последний период не закрыт.
    var isActive: Bool { periods.last?.end == nil }
    var currentPeriod: DealPeriod? { periods.last }
}

struct DealEntry: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var dealId: UUID
    var kind: EntryKind
    /// Дата записи (для «Выхода» — дата начала).
    var date: Date
    var start: Date? = nil
    var end: Date? = nil
    /// Сумма в рублях (для «Денег»).
    var amount: Int = 0
    /// true — получил, false — потратил.
    var income: Bool = true
    var note: String = ""
    var planItemId: UUID? = nil

    init(id: UUID = UUID(), dealId: UUID, kind: EntryKind, date: Date, start: Date? = nil, end: Date? = nil,
         amount: Int = 0, income: Bool = true, note: String = "", planItemId: UUID? = nil) {
        self.id = id; self.dealId = dealId; self.kind = kind; self.date = date
        self.start = start; self.end = end; self.amount = amount; self.income = income
        self.note = note; self.planItemId = planItemId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        dealId = try c.decode(UUID.self, forKey: .dealId)
        kind = try c.decodeIfPresent(EntryKind.self, forKey: .kind) ?? .visit
        start = try c.decodeIfPresent(Date.self, forKey: .start)
        end = try c.decodeIfPresent(Date.self, forKey: .end)
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? start ?? Date()
        amount = try c.decodeIfPresent(Int.self, forKey: .amount) ?? 0
        income = try c.decodeIfPresent(Bool.self, forKey: .income) ?? true
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        planItemId = try c.decodeIfPresent(UUID.self, forKey: .planItemId)
    }

    /// Длительность «Выхода» в минутах (0, если время не указано).
    var minutes: Int {
        guard let start, let end, end > start else { return 0 }
        return Int(end.timeIntervalSince(start) / 60)
    }
}

// MARK: Книги

struct Book: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var author: String = ""
    var status: BookStatus = .want
    var createdAt: Date = Date()

    init(id: UUID = UUID(), title: String, author: String = "", status: BookStatus = .want, createdAt: Date = Date()) {
        self.id = id; self.title = title; self.author = author; self.status = status; self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Без названия"
        author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        status = try c.decodeIfPresent(BookStatus.self, forKey: .status) ?? .want
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    /// Ключ для распознавания одной и той же книги при импорте.
    var matchKey: String {
        (title + "|" + author).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct BookCollection: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var bookIds: [UUID] = []

    init(id: UUID = UUID(), name: String, bookIds: [UUID] = []) {
        self.id = id; self.name = name; self.bookIds = bookIds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Подборка"
        bookIds = try c.decodeIfPresent([UUID].self, forKey: .bookIds) ?? []
    }
}

struct BookNote: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var bookId: UUID
    var date: Date = Date()
    var text: String
    var isQuote: Bool = false

    init(id: UUID = UUID(), bookId: UUID, date: Date = Date(), text: String, isQuote: Bool = false) {
        self.id = id; self.bookId = bookId; self.date = date; self.text = text; self.isQuote = isQuote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        bookId = try c.decode(UUID.self, forKey: .bookId)
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        isQuote = try c.decodeIfPresent(Bool.self, forKey: .isQuote) ?? false
    }
}

struct ReadingSession: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var bookId: UUID
    var start: Date
    var end: Date
    var planItemId: UUID? = nil

    init(id: UUID = UUID(), bookId: UUID, start: Date, end: Date, planItemId: UUID? = nil) {
        self.id = id; self.bookId = bookId; self.start = start; self.end = end; self.planItemId = planItemId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        bookId = try c.decode(UUID.self, forKey: .bookId)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decodeIfPresent(Date.self, forKey: .end) ?? start
        planItemId = try c.decodeIfPresent(UUID.self, forKey: .planItemId)
    }

    var minutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }
}

// MARK: План дня

struct PlanItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    /// День, к которому относится пункт (начало суток).
    var day: Date
    /// Название. Для пунктов из дел и книг — копия названия на момент добавления.
    var title: String
    var refKind: PlanRefKind = .simple
    var refId: UUID? = nil
    var timeKind: TimeKind = .flexible
    var plannedStart: Date? = nil
    var plannedEnd: Date? = nil
    var status: PlanStatus = .planned
    var actualStart: Date? = nil
    var actualEnd: Date? = nil
    /// Сколько раз пункт переносили (только цифра, без оценок).
    var moveCount: Int = 0
    /// Пункт появился через «⚡ Неожиданное».
    var unexpected: Bool = false
    var createdAt: Date = Date()

    init(id: UUID = UUID(), day: Date, title: String, refKind: PlanRefKind = .simple, refId: UUID? = nil,
         timeKind: TimeKind = .flexible, plannedStart: Date? = nil, plannedEnd: Date? = nil,
         status: PlanStatus = .planned, actualStart: Date? = nil, actualEnd: Date? = nil,
         moveCount: Int = 0, unexpected: Bool = false, createdAt: Date = Date()) {
        self.id = id; self.day = Calendar.current.startOfDay(for: day); self.title = title
        self.refKind = refKind; self.refId = refId; self.timeKind = timeKind
        self.plannedStart = plannedStart; self.plannedEnd = plannedEnd; self.status = status
        self.actualStart = actualStart; self.actualEnd = actualEnd; self.moveCount = moveCount
        self.unexpected = unexpected; self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        plannedStart = try c.decodeIfPresent(Date.self, forKey: .plannedStart)
        plannedEnd = try c.decodeIfPresent(Date.self, forKey: .plannedEnd)
        let d = try c.decodeIfPresent(Date.self, forKey: .day) ?? plannedStart ?? Date()
        day = Calendar.current.startOfDay(for: d)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Пункт"
        refKind = try c.decodeIfPresent(PlanRefKind.self, forKey: .refKind) ?? .simple
        refId = try c.decodeIfPresent(UUID.self, forKey: .refId)
        timeKind = try c.decodeIfPresent(TimeKind.self, forKey: .timeKind) ?? (plannedStart == nil ? .anytime : .flexible)
        status = try c.decodeIfPresent(PlanStatus.self, forKey: .status) ?? .planned
        actualStart = try c.decodeIfPresent(Date.self, forKey: .actualStart)
        actualEnd = try c.decodeIfPresent(Date.self, forKey: .actualEnd)
        moveCount = try c.decodeIfPresent(Int.self, forKey: .moveCount) ?? 0
        unexpected = try c.decodeIfPresent(Bool.self, forKey: .unexpected) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    var hasTime: Bool { timeKind != .anytime && plannedStart != nil }
    /// Начало для отображения на шкале: факт, если есть, иначе план.
    var shownStart: Date? { status == .done ? (actualStart ?? plannedStart) : plannedStart }
    var shownEnd: Date? { status == .done ? (actualEnd ?? plannedEnd) : plannedEnd }
    var isOpen: Bool { status == .planned }
}

/// Идущий таймер — один на всё приложение.
struct RunningTimer: Codable, Hashable {
    var refKind: PlanRefKind
    var refId: UUID?
    var title: String
    var start: Date
    /// Если таймер запущен из пункта плана — этот пункт закроется по «Стоп».
    var planItemId: UUID?
    /// Таймер запущен через «⚡ Неожиданное».
    var unexpected: Bool = false
}

// MARK: Корень данных

struct AppData: Codable {
    var format: String = "slavik-planner"
    var version: Int = 1
    var deals: [Deal] = []
    var entries: [DealEntry] = []
    var books: [Book] = []
    var collections: [BookCollection] = []
    var notes: [BookNote] = []
    var sessions: [ReadingSession] = []
    var planItems: [PlanItem] = []
    /// Закрытые дни (начало суток).
    var closedDays: [Date] = []
    var timer: RunningTimer? = nil

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(String.self, forKey: .format) ?? "slavik-planner"
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        deals = try c.decodeIfPresent([Deal].self, forKey: .deals) ?? []
        entries = try c.decodeIfPresent([DealEntry].self, forKey: .entries) ?? []
        books = try c.decodeIfPresent([Book].self, forKey: .books) ?? []
        collections = try c.decodeIfPresent([BookCollection].self, forKey: .collections) ?? []
        notes = try c.decodeIfPresent([BookNote].self, forKey: .notes) ?? []
        sessions = try c.decodeIfPresent([ReadingSession].self, forKey: .sessions) ?? []
        planItems = try c.decodeIfPresent([PlanItem].self, forKey: .planItems) ?? []
        closedDays = try c.decodeIfPresent([Date].self, forKey: .closedDays) ?? []
        timer = try c.decodeIfPresent(RunningTimer.self, forKey: .timer)
    }
}

// MARK: - Статистика

struct Payout: Identifiable, Hashable {
    var id: UUID          // id записи «Деньги»
    var date: Date
    var amount: Int
    /// Сколько выходов было после предыдущей выплаты до этой.
    var visits: Int
    var firstVisit: Date?
    var lastVisit: Date?
    var perVisit: Int? { visits > 0 ? amount / visits : nil }
}

struct DealStats: Hashable {
    var visits: Int = 0
    var minutes: Int = 0
    var income: Int = 0
    var expense: Int = 0
    var payouts: [Payout] = []
    /// Выходов после последней выплаты.
    var unpaid: Int = 0
}

struct BookStats: Hashable {
    var readingDays: Int = 0
    var minutes: Int = 0
}
