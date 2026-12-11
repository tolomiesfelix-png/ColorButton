import SwiftUI

/// Откуда пункт: просто строка, дело или книга.
enum DayAddSource: String, CaseIterable, Identifiable {
    case simple, deal, book
    var id: String { rawValue }
    var title: String {
        switch self {
        case .simple: return "Просто строка"
        case .deal: return "Из дел"
        case .book: return "Из книг"
        }
    }
}

/// Добавление пункта в план дня.
struct DayAddItemSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: Date
    @State private var source: DayAddSource = .simple
    @State private var title = ""
    @State private var dealId: UUID? = nil
    @State private var bookId: UUID? = nil
    @State private var timeKind: TimeKind = .flexible
    @State private var start: Date
    @State private var end: Date

    init(day: Date, presetStart: Date? = nil, presetEnd: Date? = nil) {
        let d = Calendar.current.startOfDay(for: day)
        self.day = d
        let s = presetStart ?? DayTime.defaultStart(for: d)
        _start = State(initialValue: s)
        _end = State(initialValue: presetEnd ?? s.adding(minutes: 60))
    }

    /// Книги для выбора: «Читаю», а если таких нет — «Хочу».
    private var bookChoices: [Book] {
        let reading = store.readingBooks
        return reading.isEmpty ? store.books(status: .want) : reading
    }

    private var resolvedTitle: String? {
        switch source {
        case .simple:
            let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        case .deal:
            return store.deal(dealId)?.title
        case .book:
            return store.book(bookId)?.title
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Что", selection: $source) {
                        ForEach(DayAddSource.allCases) { s in
                            Text(s.title).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    sourceField
                }
                Section {
                    Picker("Время", selection: $timeKind) {
                        ForEach(TimeKind.allCases) { k in
                            Text(k.title).tag(k)
                        }
                    }
                    if timeKind != .anytime {
                        DatePicker("С", selection: $start, displayedComponents: .hourAndMinute)
                        DatePicker("До", selection: $end, displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    Text(timeFooter)
                }
                Section {
                    Text("День: \(Fmt.full(day))")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Новый пункт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить") { save() }
                        .disabled(resolvedTitle == nil)
                }
            }
            .onChange(of: source) { _, newValue in
                switch newValue {
                case .deal:
                    if dealId == nil { dealId = store.activeDeals.first?.id }
                case .book:
                    if bookId == nil { bookId = bookChoices.first?.id }
                case .simple:
                    break
                }
            }
        }
    }

    private var timeFooter: String {
        switch timeKind {
        case .flexible: return "Гибкое время сдвигается, если перенос налезает на пункт."
        case .fixed: return "Жёсткое время не сдвигается при переносах."
        case .anytime: return "Пункт попадёт в список «Когда получится», без времени."
        }
    }

    @ViewBuilder
    private var sourceField: some View {
        switch source {
        case .simple:
            TextField("Например: купить продукты", text: $title)
                .textInputAutocapitalization(.sentences)
        case .deal:
            if store.activeDeals.isEmpty {
                Text("Активных дел пока нет — их можно добавить во вкладке «Дела».")
                    .foregroundStyle(.secondary)
            } else {
                Picker("Дело", selection: $dealId) {
                    Text("Не выбрано").tag(UUID?.none)
                    ForEach(store.activeDeals) { d in
                        Text(d.title).tag(UUID?.some(d.id))
                    }
                }
            }
        case .book:
            if bookChoices.isEmpty {
                Text("Книг со статусом «Читаю» или «Хочу» пока нет.")
                    .foregroundStyle(.secondary)
            } else {
                Picker("Книга", selection: $bookId) {
                    Text("Не выбрано").tag(UUID?.none)
                    ForEach(bookChoices) { b in
                        Text(b.title).tag(UUID?.some(b.id))
                    }
                }
            }
        }
    }

    private func save() {
        guard let t = resolvedTitle else { return }
        let refKind: PlanRefKind
        let refId: UUID?
        switch source {
        case .simple:
            refKind = .simple
            refId = nil
        case .deal:
            refKind = .deal
            refId = dealId
        case .book:
            refKind = .book
            refId = bookId
        }
        if timeKind == .anytime {
            store.addPlanItem(day: day, title: t, refKind: refKind, refId: refId,
                              timeKind: .anytime, start: nil, end: nil)
        } else {
            let r = DayTime.normalized(day: day, start: start, end: end)
            store.addPlanItem(day: day, title: t, refKind: refKind, refId: refId,
                              timeKind: timeKind, start: r.start, end: r.end)
        }
        dismiss()
    }
}
