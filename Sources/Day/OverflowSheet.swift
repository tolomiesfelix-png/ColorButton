import SwiftUI

/// «Не помещается»: по каждому пункту решает пользователь. Само ничего не удаляет.
struct OverflowSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var pending: [UUID]
    @State private var shiftAfter: Date?
    let title: String
    let note: String

    init(ids: [UUID],
         shiftAfter: Date? = nil,
         title: String = "Не помещается",
         note: String = "Эти пункты вылезли за конец дня. Что с ними сделать?") {
        _pending = State(initialValue: ids)
        _shiftAfter = State(initialValue: shiftAfter)
        self.title = title
        self.note = note
    }

    private var items: [PlanItem] {
        pending.compactMap { store.planItem($0) }.filter { $0.isOpen }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(note)
                        .foregroundStyle(.secondary)
                }
                if let after = shiftAfter, !items.isEmpty {
                    Section {
                        Button {
                            shift(after)
                        } label: {
                            Label("Сдвинуть их после \(Fmt.time(after))", systemImage: "arrow.down.to.line")
                        }
                    }
                }
                Section {
                    if items.isEmpty {
                        Label("Всё решено", systemImage: "checkmark.circle")
                            .foregroundStyle(.green)
                    }
                    ForEach(items) { item in
                        row(item)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
            .onChange(of: items.isEmpty) { _, empty in
                if empty { dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ item: PlanItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.title)
                .font(.headline)
            Text(Fmt.range(item.plannedStart, item.plannedEnd))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button("На завтра") {
                    store.moveToTomorrow(item.id)
                    drop(item.id)
                }
                Button("Пропустить") {
                    store.skip(item.id)
                    drop(item.id)
                }
                Button("Оставить как есть") {
                    drop(item.id)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 4)
    }

    private func drop(_ id: UUID) {
        pending.removeAll { $0 == id }
    }

    private func shift(_ after: Date) {
        let over = store.shift(items.map { $0.id }, startingAt: after)
        shiftAfter = nil
        pending = over.map { $0.id }
    }
}
