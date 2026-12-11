import SwiftUI

/// «⚡ Неожиданное» = «Начать сейчас»: выбрать дело или назвать новое, таймер пойдёт сразу.
struct UnexpectedSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var stopping: DayTimerSnapshot? = nil

    init() {}

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var suggestions: [Deal] {
        let all = store.activeDeals
        guard !trimmed.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
    }

    private var hasExactActive: Bool {
        let key = trimmed.lowercased()
        return store.activeDeals.contains { $0.title.lowercased() == key }
    }

    private var running: Bool { store.timer != nil }

    var body: some View {
        NavigationStack {
            List {
                if let t = store.timer {
                    Section {
                        Text("Сейчас идёт таймер «\(t.title)». Чтобы начать новое, сначала остановите его.")
                        Button {
                            stopping = DayTimerSnapshot(timer: t)
                        } label: {
                            Label("Остановить «\(t.title)»", systemImage: "stop.fill")
                        }
                    }
                }

                Section {
                    TextField("Что сейчас делаете?", text: $text)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.go)
                        .onSubmit { submit() }
                } footer: {
                    Text("Время начала запишется само. По «Стоп» его можно поправить.")
                }

                if !trimmed.isEmpty && !hasExactActive {
                    Section {
                        Button {
                            createAndStart()
                        } label: {
                            Label("Создать дело «\(trimmed)» и начать", systemImage: "plus.circle")
                        }
                        Button {
                            startSimple()
                        } label: {
                            Label("Просто начать без дела", systemImage: "play")
                        }
                    }
                    .disabled(running)
                }

                if !suggestions.isEmpty {
                    Section {
                        ForEach(suggestions) { d in
                            Button {
                                start(deal: d)
                            } label: {
                                HStack {
                                    Text(d.title)
                                        .foregroundStyle(.primary)
                                    Spacer(minLength: 4)
                                    Image(systemName: "play.fill")
                                        .foregroundStyle(Palette.accent)
                                }
                            }
                        }
                    } header: {
                        Text(trimmed.isEmpty ? "Активные дела" : "Подходящие дела")
                    }
                    .disabled(running)
                }

                if trimmed.isEmpty {
                    Section {
                        Button {
                            startSimple()
                        } label: {
                            Label("Просто начать без дела", systemImage: "play")
                        }
                    }
                    .disabled(running)
                }
            }
            .navigationTitle("Неожиданное")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
            .sheet(item: $stopping) { s in
                TimerStopSheet(timer: s.timer)
            }
        }
    }

    private func submit() {
        guard !running, !trimmed.isEmpty else { return }
        let key = trimmed.lowercased()
        if let d = store.activeDeals.first(where: { $0.title.lowercased() == key }) {
            start(deal: d)
        } else {
            createAndStart()
        }
    }

    private func start(deal d: Deal) {
        guard !running else { return }
        store.startTimer(refKind: .deal, refId: d.id, title: d.title, unexpected: true)
        dismiss()
    }

    private func createAndStart() {
        guard !running, !trimmed.isEmpty else { return }
        let d = store.addDeal(title: trimmed, unexpected: true)
        start(deal: d)
    }

    private func startSimple() {
        guard !running else { return }
        store.startTimer(refKind: .simple, refId: nil, title: trimmed.isEmpty ? "Неожиданное" : trimmed, unexpected: true)
        dismiss()
    }
}
