import SwiftUI

/// «Закрыть день»: решение по каждому неотмеченному пункту, вне плана, деньги, итог.
struct CloseDaySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: Date
    @State private var otherTime: DayItemRef? = nil
    @State private var showAddDone = false
    @State private var showMoney = false
    @State private var confirmSkipAll = false

    init(day: Date) {
        self.day = Calendar.current.startOfDay(for: day)
    }

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        let open = store.dayOpenItems(on: day)
        let extra = store.dayUnexpectedDone(on: day)
        let sum = store.summary(of: day)
        NavigationStack {
            List {
                Section {
                    Text(Fmt.full(day))
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)

                Section {
                    if open.isEmpty {
                        Label("Всё отмечено", systemImage: "checkmark.circle")
                            .foregroundStyle(.green)
                    }
                    ForEach(open) { item in
                        openRow(item)
                    }
                    if open.count > 1 {
                        Button("Всё пропустил", role: .destructive) {
                            confirmSkipAll = true
                        }
                    }
                } header: {
                    Text("Не отмечено")
                }

                if !extra.isEmpty {
                    Section {
                        ForEach(extra) { item in
                            HStack(spacing: 8) {
                                Image(systemName: "bolt.fill")
                                    .foregroundStyle(Palette.unexpected)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                    Text(Fmt.range(item.shownStart, item.shownEnd))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Было вне плана")
                    }
                }

                Section {
                    Button {
                        showAddDone = true
                    } label: {
                        Label("Было, но не записал", systemImage: "plus")
                    }
                    Button {
                        showMoney = true
                    } label: {
                        Label(isToday ? "Деньги за сегодня" : "Деньги за этот день", systemImage: "plus")
                    }
                }

                Section {
                    Text("Сделано \(sum.done) из \(sum.total) · Свободно \(Fmt.minutes(sum.freeMinutes))")
                    if sum.workedMinutes > 0 {
                        Text("Занято: \(Fmt.minutes(sum.workedMinutes))")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Итог")
                }

                Section {
                    Button {
                        store.closeDay(day)
                        dismiss()
                    } label: {
                        Text("Готово")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    if !open.isEmpty {
                        Text("Неотмеченные пункты останутся как есть.")
                    }
                }
            }
            .navigationTitle("Закрыть день")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Позже") { dismiss() }
                }
            }
            .confirmationDialog("Отметить все пункты пропущенными?", isPresented: $confirmSkipAll, titleVisibility: .visible) {
                Button("Всё пропустил", role: .destructive) {
                    for item in store.dayOpenItems(on: day) { store.skip(item.id) }
                }
                Button("Отмена", role: .cancel) {}
            }
            .sheet(item: $otherTime) { ref in
                NavigationStack {
                    if let item = store.planItem(ref.id) {
                        DayOtherTimeForm(item: item, onFinish: { otherTime = nil })
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Отмена") { otherTime = nil }
                                }
                            }
                    } else {
                        Text("Пункт не найден").foregroundStyle(.secondary)
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showAddDone) {
                DayAddDoneSheet(day: day)
            }
            .sheet(isPresented: $showMoney) {
                DayMoneySheet(day: day)
            }
        }
    }

    // MARK: Неотмеченный пункт

    private func openRow(_ item: PlanItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.title)
                .font(.headline)
            Text(Fmt.range(item.plannedStart, item.plannedEnd))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    asPlannedButton(item)
                    otherTimeButton(item)
                    skipButton(item)
                    tomorrowButton(item)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        asPlannedButton(item)
                        otherTimeButton(item)
                    }
                    HStack(spacing: 6) {
                        skipButton(item)
                        tomorrowButton(item)
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    private func asPlannedButton(_ item: PlanItem) -> some View {
        Button {
            store.completeAsPlanned(item.id)
        } label: {
            Text(item.hasTime ? "Как в плане" : "Сделано").lineLimit(1)
        }
    }

    private func otherTimeButton(_ item: PlanItem) -> some View {
        Button {
            otherTime = DayItemRef(id: item.id)
        } label: {
            Text("Другое время").lineLimit(1)
        }
    }

    private func skipButton(_ item: PlanItem) -> some View {
        Button {
            store.skip(item.id)
        } label: {
            Text("Пропустил").lineLimit(1)
        }
    }

    private func tomorrowButton(_ item: PlanItem) -> some View {
        Button {
            store.moveToTomorrow(item.id)
        } label: {
            Text("На завтра").lineLimit(1)
        }
    }
}

// MARK: - «+ Было, но не записал»

struct DayAddDoneSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: Date
    @State private var useDeal = false
    @State private var title = ""
    @State private var dealId: UUID? = nil
    @State private var start: Date
    @State private var end: Date

    init(day: Date) {
        let d = Calendar.current.startOfDay(for: day)
        self.day = d
        let base = Calendar.current.isDateInToday(d) ? Date().roundedTo5 : d.at(hour: 12)
        _start = State(initialValue: base.adding(minutes: -60))
        _end = State(initialValue: base)
    }

    private var resolvedTitle: String? {
        if useDeal { return store.deal(dealId)?.title }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Что", selection: $useDeal) {
                        Text("Название").tag(false)
                        Text("Дело").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if useDeal {
                        if store.activeDeals.isEmpty {
                            Text("Активных дел пока нет.")
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Дело", selection: $dealId) {
                                Text("Не выбрано").tag(UUID?.none)
                                ForEach(store.activeDeals) { d in
                                    Text(d.title).tag(UUID?.some(d.id))
                                }
                            }
                        }
                    } else {
                        TextField("Что было", text: $title)
                            .textInputAutocapitalization(.sentences)
                    }
                }
                Section {
                    DatePicker("С", selection: $start, displayedComponents: .hourAndMinute)
                    DatePicker("До", selection: $end, displayedComponents: .hourAndMinute)
                } header: {
                    Text("Время")
                }
            }
            .navigationTitle("Было, но не записал")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }
                        .disabled(resolvedTitle == nil)
                }
            }
            .onChange(of: useDeal) { _, newValue in
                if newValue && dealId == nil { dealId = store.activeDeals.first?.id }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let t = resolvedTitle else { return }
        let r = DayTime.normalized(day: day, start: start, end: end)
        store.addDoneItem(day: day, title: t,
                          refKind: useDeal ? .deal : .simple,
                          refId: useDeal ? dealId : nil,
                          start: r.start, end: r.end, unexpected: true)
        dismiss()
    }
}

// MARK: - «+ Деньги за сегодня»

struct DayMoneySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: Date
    @State private var dealId: UUID? = nil
    @State private var amountText = ""
    @State private var income = true

    private var amount: Int? {
        let digits = amountText.filter { "0123456789".contains($0) }
        guard let v = Int(digits), v > 0 else { return nil }
        return v
    }

    var body: some View {
        NavigationStack {
            Form {
                if store.activeDeals.isEmpty {
                    Section {
                        Text("Деньги записываются к делу, а активных дел пока нет.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        Picker("Дело", selection: $dealId) {
                            Text("Не выбрано").tag(UUID?.none)
                            ForEach(store.activeDeals) { d in
                                Text(d.title).tag(UUID?.some(d.id))
                            }
                        }
                        Picker("Направление", selection: $income) {
                            Text("Получил").tag(true)
                            Text("Потратил").tag(false)
                        }
                        .pickerStyle(.segmented)
                        TextField("Сумма, ₽", text: $amountText)
                            .keyboardType(.numberPad)
                    }
                }
            }
            .navigationTitle("Деньги")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }
                        .disabled(dealId == nil || amount == nil)
                }
            }
            .onAppear {
                if dealId == nil { dealId = store.activeDeals.first?.id }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let id = dealId, let a = amount else { return }
        let date = Calendar.current.startOfDay(for: day).withTime(of: Date())
        store.addMoney(dealId: id, date: date, amount: a, income: income)
        dismiss()
    }
}
