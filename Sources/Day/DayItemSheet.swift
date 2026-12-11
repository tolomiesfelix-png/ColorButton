import SwiftUI

/// Лист действий пункта плана.
struct DayItemSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let itemId: UUID
    @State private var confirmDelete = false

    init(itemId: UUID) {
        self.itemId = itemId
    }

    var body: some View {
        NavigationStack {
            Group {
                if let item = store.planItem(itemId) {
                    content(item)
                } else {
                    ContentUnavailableView("Пункт удалён", systemImage: "trash")
                }
            }
            .navigationTitle("Пункт плана")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func content(_ item: PlanItem) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Palette.color(for: item))
                            .frame(width: 10, height: 10)
                        Text(item.title)
                            .font(.title3.bold())
                            .strikethrough(item.status == .skipped)
                    }
                    Text(DayText.timeLine(item))
                        .foregroundStyle(.secondary)
                    Text(DayText.details(item))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }

            if item.isOpen {
                Section {
                    Button {
                        store.completeAsPlanned(item.id)
                        dismiss()
                    } label: {
                        Label(item.hasTime ? "Готово как в плане" : "Готово", systemImage: "checkmark.circle")
                    }
                    Button {
                        finishNow(item)
                    } label: {
                        Label("Закончил сейчас", systemImage: "clock.badge.checkmark")
                    }
                    NavigationLink {
                        DayOtherTimeForm(item: item, onFinish: { dismiss() })
                    } label: {
                        Label("Другое время", systemImage: "clock")
                    }
                    Button {
                        store.startTimer(refKind: item.refKind, refId: item.refId, title: item.title, planItemId: item.id)
                        dismiss()
                    } label: {
                        Label("Начать", systemImage: "play.fill")
                    }
                    .disabled(store.timer != nil)
                } footer: {
                    if let t = store.timer {
                        Text("Уже идёт таймер «\(t.title)». Новый можно начать после «Стоп».")
                    }
                }

                Section {
                    NavigationLink {
                        DayRescheduleForm(item: item, onFinish: { dismiss() })
                    } label: {
                        Label("Перенести", systemImage: "clock.arrow.circlepath")
                    }
                    Button {
                        store.moveToTomorrow(item.id)
                        dismiss()
                    } label: {
                        Label("На завтра", systemImage: "arrow.right.to.line")
                    }
                    Button {
                        store.skip(item.id)
                        dismiss()
                    } label: {
                        Label("Пропустить", systemImage: "forward")
                    }
                    if item.hasTime {
                        Toggle(isOn: fixedBinding) {
                            Label("Жёсткое время", systemImage: "lock")
                        }
                    }
                }
            } else {
                Section {
                    Button {
                        store.reopen(item.id)
                    } label: {
                        Label("Вернуть", systemImage: "arrow.uturn.backward")
                    }
                } footer: {
                    Text(item.status == .done ? "Пункт снова станет неотмеченным, связанная запись удалится." : "Пункт снова станет неотмеченным.")
                }
            }

            Section {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
            }
        }
        .confirmationDialog("Удалить пункт?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                store.deletePlanItem(itemId)
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    private var fixedBinding: Binding<Bool> {
        Binding(
            get: { store.planItem(itemId)?.timeKind == .fixed },
            set: { store.daySetFixed(itemId, $0) }
        )
    }

    private func finishNow(_ item: PlanItem) {
        let now = Date()
        var s = item.plannedStart ?? now
        if s > now { s = now }
        store.complete(item.id, start: s, end: now)
        dismiss()
    }
}

/// «Перенести»: новое время сегодня, со сдвигом гибких пунктов ниже.
struct DayRescheduleForm: View {
    @Environment(AppStore.self) private var store
    let item: PlanItem
    let onFinish: () -> Void
    @State private var newStart: Date
    @State private var shiftOthers = true
    @State private var overflow: DayIDList? = nil

    init(item: PlanItem, onFinish: @escaping () -> Void) {
        self.item = item
        self.onFinish = onFinish
        let base: Date
        if let s = item.plannedStart {
            base = s.adding(minutes: 60)
        } else {
            base = DayTime.defaultStart(for: item.day)
        }
        _newStart = State(initialValue: base)
    }

    var body: some View {
        Form {
            Section {
                Text(item.title)
                    .font(.headline)
                Text("Сейчас: \(Fmt.range(item.plannedStart, item.plannedEnd))")
                    .foregroundStyle(.secondary)
            }
            Section {
                DatePicker("Новое начало", selection: $newStart, displayedComponents: .hourAndMinute)
                HStack(spacing: 8) {
                    Button("+30 мин") { newStart = newStart.adding(minutes: 30) }
                    Button("+1 ч") { newStart = newStart.adding(minutes: 60) }
                    Button("+2 ч") { newStart = newStart.adding(minutes: 120) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Toggle("Сдвинуть гибкие пункты ниже", isOn: $shiftOthers)
                Button {
                    apply()
                } label: {
                    Text("Перенести").fontWeight(.semibold)
                }
            } header: {
                Text("Позже в этот день")
            } footer: {
                Text("Жёсткие пункты не сдвигаются. Что не поместится в день — решите сами.")
            }
            Section {
                Button("На завтра") {
                    store.moveToTomorrow(item.id)
                    onFinish()
                }
                Button("В «Когда получится»") {
                    store.dayMakeAnytime(item.id)
                    onFinish()
                }
            }
        }
        .navigationTitle("Перенести")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $overflow, onDismiss: onFinish) { list in
            OverflowSheet(ids: list.ids)
        }
    }

    private func apply() {
        let s = item.day.startOfDay.withTime(of: newStart)
        let over = store.move(item.id, toStart: s, shiftOthers: shiftOthers)
        if over.isEmpty {
            onFinish()
        } else {
            overflow = DayIDList(ids: over.map { $0.id })
        }
    }
}

/// «Другое время»: отметить сделанным с фактическим временем.
struct DayOtherTimeForm: View {
    @Environment(AppStore.self) private var store
    let item: PlanItem
    let onFinish: () -> Void
    @State private var start: Date
    @State private var end: Date

    init(item: PlanItem, onFinish: @escaping () -> Void) {
        self.item = item
        self.onFinish = onFinish
        let s = item.plannedStart ?? item.day.startOfDay.withTime(of: Date())
        _start = State(initialValue: s)
        _end = State(initialValue: item.plannedEnd ?? s.adding(minutes: 30))
    }

    var body: some View {
        Form {
            Section {
                Text(item.title)
                    .font(.headline)
                Text("План: \(Fmt.range(item.plannedStart, item.plannedEnd))")
                    .foregroundStyle(.secondary)
            }
            Section {
                DatePicker("Начало", selection: $start, displayedComponents: .hourAndMinute)
                DatePicker("Конец", selection: $end, displayedComponents: .hourAndMinute)
            } header: {
                Text("Как было на самом деле")
            }
            Section {
                Button {
                    save()
                } label: {
                    Text("Отметить сделанным").fontWeight(.semibold)
                }
            }
        }
        .navigationTitle("Другое время")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func save() {
        let r = DayTime.normalized(day: item.day, start: start, end: end)
        store.complete(item.id, start: r.start, end: r.end)
        onFinish()
    }
}
