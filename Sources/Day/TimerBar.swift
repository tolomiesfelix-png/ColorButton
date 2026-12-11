import SwiftUI

/// Полоса идущего таймера над таб-баром — как мини-плеер. Своя копия в каждой вкладке.
struct TimerBar: View {
    @Environment(AppStore.self) private var store
    @State private var stopping: DayTimerSnapshot? = nil

    init() {}

    var body: some View {
        // Пустой ZStack нулевой высоты держит лист «Стоп» открытым,
        // даже когда после остановки таймера полоса исчезает.
        ZStack {
            Color.clear.frame(height: 0)
            if let t = store.timer {
                bar(t)
            }
        }
        .sheet(item: $stopping) { s in
            TimerStopSheet(timer: s.timer)
        }
    }

    private func bar(_ t: RunningTimer) -> some View {
        Button {
            stopping = DayTimerSnapshot(timer: t)
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(t.unexpected ? Palette.unexpected : Color.red)
                    .frame(width: 10, height: 10)
                Text(t.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Fmt.clock(max(0, Int(ctx.date.timeIntervalSince(t.start)))))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Text("· Стоп")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Image(systemName: "stop.fill")
                    .font(.caption)
                    .foregroundStyle(Palette.accent)
                    .frame(width: 28, height: 28)
                    .background(Palette.accent.opacity(0.15), in: Circle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        .accessibilityLabel("Таймер: \(t.title). Остановить")
    }
}

/// «Стоп»: поправить начало и конец, сохранить, решить с пунктами, на которые налезло.
struct TimerStopSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let timer: RunningTimer
    @State private var start: Date
    @State private var end: Date
    @State private var overlapIds: [UUID]? = nil
    @State private var savedEnd: Date = Date()
    @State private var confirmCancel = false

    init(timer: RunningTimer) {
        self.timer = timer
        _start = State(initialValue: timer.start)
        _end = State(initialValue: Date())
    }

    var body: some View {
        if let ids = overlapIds {
            OverflowSheet(ids: ids,
                          shiftAfter: savedEnd,
                          title: "Налезло на план",
                          note: "Время таймера пересеклось с этими пунктами. Можно сдвинуть их после \(Fmt.time(savedEnd)) или решить по каждому.")
        } else {
            editor
        }
    }

    private var editor: some View {
        NavigationStack {
            Form {
                Section {
                    Text(timer.title)
                        .font(.headline)
                    if timer.unexpected {
                        Label("Неожиданное", systemImage: "bolt.fill")
                            .foregroundStyle(Palette.unexpected)
                    }
                }
                Section {
                    DatePicker("Начало", selection: $start, displayedComponents: .hourAndMinute)
                    DatePicker("Конец", selection: $end, displayedComponents: .hourAndMinute)
                    Text("Всего: \(Fmt.minutes(DayTime.minutesBetween(start, max(start, end))))")
                        .foregroundStyle(.secondary)
                } footer: {
                    Text("Можно поправить, если таймер забыли выключить или был перерыв.")
                }
                Section {
                    Button {
                        save()
                    } label: {
                        Text("Стоп и сохранить")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                }
                Section {
                    Button("Отменить таймер", role: .destructive) {
                        confirmCancel = true
                    }
                } footer: {
                    Text("Таймер исчезнет, время не сохранится.")
                }
            }
            .navigationTitle("Стоп")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Пусть идёт") { dismiss() }
                }
            }
            .confirmationDialog("Отменить таймер?", isPresented: $confirmCancel, titleVisibility: .visible) {
                Button("Отменить таймер", role: .destructive) {
                    store.cancelTimer()
                    dismiss()
                }
                Button("Не отменять", role: .cancel) {}
            } message: {
                Text("Записанное время не сохранится.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard store.timer != nil else {
            dismiss()
            return
        }
        let s = start
        let e = max(start, end)
        let id = store.stopTimer(start: s, end: e)
        let day = store.planItem(id)?.day ?? Calendar.current.startOfDay(for: s)
        let over = store.overlapping(day: day, start: s, end: e, excluding: id)
        if over.isEmpty {
            dismiss()
        } else {
            savedEnd = e
            overlapIds = over.map { $0.id }
        }
    }
}
