import SwiftUI

// MARK: - Новое дело / изменить дело

struct NewDealSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let editingId: UUID?

    @State private var title = ""
    @State private var tagsText = ""
    @State private var unexpected = false
    @State private var unit = "раз"
    @State private var start = Date()
    @State private var showMore = false
    @State private var loaded = false

    init(editingId: UUID? = nil) {
        self.editingId = editingId
    }

    private var isEditing: Bool { editingId != nil }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var currentTags: [String] { DealText.parseTags(tagsText) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $title)
                }
                Section {
                    DisclosureGroup("Подробнее", isExpanded: $showMore) {
                        tagsFields
                        Toggle(isOn: $unexpected) {
                            Label("Неожиданное", systemImage: "bolt.fill")
                        }
                        unitFields
                        DatePicker(startLabel, selection: $start, displayedComponents: .date)
                    }
                } footer: {
                    if !showMore {
                        Text("Ярлыки, «неожиданное», единица и дата начала — по желанию.")
                    }
                }
            }
            .navigationTitle(isEditing ? "Изменить дело" : "Новое дело")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Сохранить" : "Создать") { save() }
                        .disabled(trimmedTitle.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var startLabel: String {
        if let id = editingId, let deal = store.deal(id), deal.periods.count > 1 {
            return "Начало периода"
        }
        return "Дата начала"
    }

    @ViewBuilder
    private var tagsFields: some View {
        TextField("Ярлыки через запятую", text: $tagsText)
            .textInputAutocapitalization(.never)
        let suggestions = store.allTags.filter { !currentTags.contains($0) }
        if !suggestions.isEmpty {
            DealFlowLayout(spacing: 6) {
                ForEach(suggestions, id: \.self) { tag in
                    Button {
                        addTag(tag)
                    } label: {
                        DealChip(text: "+ " + tag)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private var unitFields: some View {
        HStack {
            Text("Единица")
            Spacer()
            TextField("раз", text: $unit)
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never)
        }
        DealFlowLayout(spacing: 6) {
            ForEach(DealText.unitSuggestions, id: \.self) { u in
                Button {
                    unit = u
                } label: {
                    DealChip(text: u, color: unit == u ? Palette.accent : .secondary)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 2)
    }

    private func addTag(_ tag: String) {
        var tags = currentTags
        if !tags.contains(tag) { tags.append(tag) }
        tagsText = tags.joined(separator: ", ")
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let id = editingId, let deal = store.deal(id) else { return }
        title = deal.title
        tagsText = deal.tags.joined(separator: ", ")
        unexpected = deal.unexpected
        unit = deal.unit
        start = deal.currentPeriod?.start ?? deal.createdAt
        showMore = true
    }

    private func save() {
        let name = trimmedTitle
        guard !name.isEmpty else { return }
        let cleanUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalUnit = cleanUnit.isEmpty ? "раз" : cleanUnit
        if let id = editingId {
            if var deal = store.deal(id) {
                deal.title = name
                deal.tags = currentTags
                deal.unexpected = unexpected
                deal.unit = finalUnit
                if let last = deal.periods.indices.last {
                    deal.periods[last].start = start.startOfDay
                }
                store.updateDeal(deal)
            }
        } else {
            store.addDeal(title: name, tags: currentTags, unexpected: unexpected,
                          unit: finalUnit, start: start.startOfDay)
        }
        dismiss()
    }
}

// MARK: - «+ Выход» (новый или изменить)

struct DealVisitSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let dealId: UUID
    private let entry: DealEntry?

    @State private var day: Date
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var hasTime: Bool
    @State private var note: String

    init(dealId: UUID, entry: DealEntry? = nil) {
        self.dealId = dealId
        self.entry = entry
        if let entry {
            let s = entry.start ?? entry.date
            _day = State(initialValue: s)
            _startTime = State(initialValue: s)
            _endTime = State(initialValue: entry.end ?? s.adding(minutes: 60))
            _hasTime = State(initialValue: entry.end != nil)
            _note = State(initialValue: entry.note)
        } else {
            let end = Date().roundedTo5
            let start = end.adding(minutes: -60)
            _day = State(initialValue: start)
            _startTime = State(initialValue: start)
            _endTime = State(initialValue: end)
            _hasTime = State(initialValue: true)
            _note = State(initialValue: "")
        }
    }

    /// Итоговые начало и конец с учётом выбранного дня (конец после полуночи — на следующий день).
    private var resolved: (start: Date, end: Date?) {
        guard hasTime else { return (day.startOfDay, nil) }
        let s = day.withTime(of: startTime)
        var e = day.withTime(of: endTime)
        if e == s { return (s, nil) }
        if e < s { e = e.adding(days: 1) }
        return (s, e)
    }

    var body: some View {
        let r = resolved
        NavigationStack {
            Form {
                if let deal = store.deal(dealId) {
                    Section {
                        Text(deal.title).font(.headline)
                    }
                }
                Section {
                    DatePicker("День", selection: $day, displayedComponents: .date)
                    Toggle("Указать время", isOn: $hasTime)
                    if hasTime {
                        DatePicker("С", selection: $startTime, displayedComponents: .hourAndMinute)
                        DatePicker("По", selection: $endTime, displayedComponents: .hourAndMinute)
                    }
                } footer: {
                    if hasTime, let e = r.end {
                        let m = Int(e.timeIntervalSince(r.start) / 60)
                        let nextDay = !Calendar.current.isDate(e, inSameDayAs: r.start)
                        Text(Fmt.minutes(m) + (nextDay ? " · окончание на следующий день" : ""))
                    }
                }
                Section {
                    TextField("Заметка", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                }
            }
            .navigationTitle(entry == nil ? "+ Выход" : "Выход")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(entry == nil ? "Добавить" : "Сохранить") { save() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let r = resolved
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if var e = entry {
            e.date = r.start
            e.start = r.start
            e.end = r.end
            e.note = text
            store.updateEntry(e)
        } else if store.deal(dealId) != nil {
            store.addVisit(dealId: dealId, start: r.start, end: r.end, note: text)
        }
        dismiss()
    }
}

// MARK: - «+ Деньги» (новые или изменить)

struct DealMoneySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let dealId: UUID
    private let entry: DealEntry?

    @State private var amountText: String
    @State private var income: Bool
    @State private var date: Date
    @State private var note: String
    @FocusState private var amountFocused: Bool

    init(dealId: UUID, entry: DealEntry? = nil) {
        self.dealId = dealId
        self.entry = entry
        if let entry {
            _amountText = State(initialValue: entry.amount > 0 ? String(entry.amount) : "")
            _income = State(initialValue: entry.income)
            _date = State(initialValue: entry.date)
            _note = State(initialValue: entry.note)
        } else {
            _amountText = State(initialValue: "")
            _income = State(initialValue: true)
            _date = State(initialValue: Date())
            _note = State(initialValue: "")
        }
    }

    private var amount: Int? {
        guard let v = DealText.amount(from: amountText), v > 0 else { return nil }
        return v
    }

    var body: some View {
        NavigationStack {
            Form {
                if let deal = store.deal(dealId) {
                    Section {
                        Text(deal.title).font(.headline)
                    }
                }
                Section {
                    Picker("Вид", selection: $income) {
                        Text("Получил").tag(true)
                        Text("Потратил").tag(false)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("Сумма", text: $amountText)
                            .keyboardType(.numberPad)
                            .focused($amountFocused)
                            .font(.title3)
                        Text("₽").foregroundStyle(.secondary)
                    }
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                }
                Section {
                    TextField("Заметка", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                }
            }
            .navigationTitle(entry == nil ? "+ Деньги" : "Деньги")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(entry == nil ? "Добавить" : "Сохранить") { save() }
                        .disabled(amount == nil)
                }
            }
            .onAppear {
                if entry == nil { amountFocused = true }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let value = amount else { return }
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if var e = entry {
            e.amount = value
            e.income = income
            e.date = date
            e.note = text
            store.updateEntry(e)
        } else if store.deal(dealId) != nil {
            store.addMoney(dealId: dealId, date: date, amount: value, income: income, note: text)
        }
        dismiss()
    }
}
