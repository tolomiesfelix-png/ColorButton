import SwiftUI

/// Выбор периода в карточке дела.
enum DealPeriodChoice: Hashable {
    case current
    case period(UUID)
    case all
}

/// Листы карточки дела — один `.sheet(item:)` на всё.
enum DealDetailSheet: Identifiable {
    case visit
    case money
    case editEntry(DealEntry)
    case edit
    case plan

    var id: String {
        switch self {
        case .visit: return "visit"
        case .money: return "money"
        case .editEntry(let e): return "entry-\(e.id.uuidString)"
        case .edit: return "edit"
        case .plan: return "plan"
        }
    }
}

/// Карточка дела: период, статистика, выплаты, записи.
struct DealDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let dealId: UUID

    @State private var choice: DealPeriodChoice = .current
    @State private var sheet: DealDetailSheet? = nil
    @State private var confirmFinish = false
    @State private var confirmDelete = false

    init(dealId: UUID) {
        self.dealId = dealId
    }

    var body: some View {
        if let deal = store.deal(dealId) {
            content(deal)
        } else {
            ContentUnavailableView("Дело удалено", systemImage: "trash",
                                   description: Text("Этого дела больше нет."))
        }
    }

    // MARK: Период

    private func resolvedPeriod(_ deal: Deal) -> DealPeriod? {
        switch choice {
        case .current:
            return deal.currentPeriod
        case .period(let id):
            return deal.periods.first(where: { $0.id == id }) ?? deal.currentPeriod
        case .all:
            return nil
        }
    }

    private func choiceLabel(_ deal: Deal) -> String {
        guard let p = resolvedPeriod(deal) else { return "Общее · все периоды" }
        return DealText.periodLabel(number: store.dealPeriodNumber(p, in: deal), period: p)
    }

    // MARK: Экран

    private func content(_ deal: Deal) -> some View {
        let period = resolvedPeriod(deal)
        let stats = store.stats(dealId: deal.id, period: period)
        let entries = store.entries(dealId: deal.id, period: period)
        let showUnpaid = stats.unpaid > 0 && (!stats.payouts.isEmpty || stats.income > 0)

        return List {
            headerSection(deal)
            periodSection(deal)
            tilesSection(deal, stats)
            if showUnpaid {
                Section {
                    Label("Без оплаты: \(Fmt.units(stats.unpaid, deal.unit))", systemImage: "hourglass")
                        .foregroundStyle(.orange)
                        .font(.subheadline.weight(.semibold))
                }
                .listRowBackground(Color.orange.opacity(0.12))
            }
            if !stats.payouts.isEmpty {
                payoutsSection(deal, stats.payouts)
            }
            entriesSection(deal, entries)
        }
        .listStyle(.insetGrouped)
        .navigationTitle(deal.title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                actionsMenu(deal)
            }
        }
        .safeAreaInset(edge: .bottom) {
            bottomButtons
        }
        .sheet(item: $sheet) { s in
            sheetView(s, deal: deal)
        }
        .confirmationDialog("Завершить дело?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Завершить") {
                store.finishDeal(deal.id)
                choice = .current
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Дело уйдёт в «Завершённые». Его можно возобновить — тогда начнётся новый период.")
        }
        .alert("Удалить дело?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) {
                dismiss()
                store.deleteDeal(deal.id)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Удалятся и все записи по нему: выходы и деньги. Отменить нельзя.")
        }
    }

    @ViewBuilder
    private func headerSection(_ deal: Deal) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                if !deal.tags.isEmpty || deal.unexpected {
                    DealFlowLayout(spacing: 6) {
                        if deal.unexpected {
                            DealChip(text: "⚡ неожиданное", color: Palette.unexpected)
                        }
                        ForEach(deal.tags, id: \.self) { tag in
                            DealChip(text: tag)
                        }
                    }
                }
                Text(statusText(deal))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
    }

    private func statusText(_ deal: Deal) -> String {
        if deal.isActive {
            let start = deal.currentPeriod?.start ?? deal.createdAt
            return "Активное с \(Fmt.dayMonth(start))"
        }
        if let end = deal.currentPeriod?.end {
            return "Завершено \(Fmt.dayMonth(end))"
        }
        return "Завершено"
    }

    @ViewBuilder
    private func periodSection(_ deal: Deal) -> some View {
        Section {
            Menu {
                ForEach(Array(deal.periods.enumerated()), id: \.element.id) { index, p in
                    Button {
                        choice = (index == deal.periods.count - 1) ? .current : .period(p.id)
                    } label: {
                        let label = DealText.periodLabel(number: index + 1, period: p)
                        if resolvedPeriod(deal)?.id == p.id {
                            Label(label, systemImage: "checkmark")
                        } else {
                            Text(label)
                        }
                    }
                }
                Divider()
                Button {
                    choice = .all
                } label: {
                    if choice == .all {
                        Label("Общее", systemImage: "checkmark")
                    } else {
                        Text("Общее")
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "calendar")
                    Text(choiceLabel(deal))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
        } footer: {
            if choice == .all && deal.periods.count > 1 {
                Text("Сумма за все периоды вместе.")
            }
        }
    }

    @ViewBuilder
    private func tilesSection(_ deal: Deal, _ s: DealStats) -> some View {
        Section {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    DealStatTile(title: "Выходы", value: Fmt.units(s.visits, deal.unit))
                    DealStatTile(title: "Часы", value: Fmt.minutes(s.minutes))
                }
                HStack(spacing: 10) {
                    DealStatTile(title: "Получено", value: Fmt.rub(s.income))
                    DealStatTile(title: "Потрачено", value: Fmt.rub(s.expense))
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private func payoutsSection(_ deal: Deal, _ payouts: [Payout]) -> some View {
        Section {
            ForEach(payouts) { p in
                Text(payoutText(p, unit: deal.unit))
                    .font(.subheadline)
            }
        } header: {
            Text("Выплаты")
        }
    }

    private func payoutText(_ p: Payout, unit: String) -> String {
        var parts = [Fmt.rub(p.amount), Fmt.units(p.visits, unit)]
        if let per = p.perVisit {
            parts.append("\(Fmt.rub(per))/\(unit)")
        }
        parts.append(Fmt.shortDay(p.date))
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func entriesSection(_ deal: Deal, _ entries: [DealEntry]) -> some View {
        Section {
            if entries.isEmpty {
                Text("Записей пока нет. Добавьте выход или деньги кнопками внизу.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(entries) { e in
                Button {
                    sheet = .editEntry(e)
                } label: {
                    DealEntryRow(entry: e)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        store.deleteEntry(e.id)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                }
            }
        } header: {
            Text("Записи")
        }
    }

    private var bottomButtons: some View {
        HStack(spacing: 12) {
            Button {
                sheet = .visit
            } label: {
                Text("+ Выход")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            Button {
                sheet = .money
            } label: {
                Text("+ Деньги")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func actionsMenu(_ deal: Deal) -> some View {
        Menu {
            Button {
                store.startTimer(refKind: .deal, refId: deal.id, title: deal.title)
            } label: {
                Label(store.timer == nil ? "Начать сейчас" : "Таймер уже идёт", systemImage: "play.fill")
            }
            .disabled(store.timer != nil)
            Button {
                sheet = .plan
            } label: {
                Label("В план", systemImage: "calendar.badge.plus")
            }
            Button {
                sheet = .edit
            } label: {
                Label("Изменить", systemImage: "pencil")
            }
            if deal.isActive {
                Button {
                    confirmFinish = true
                } label: {
                    Label("Завершить", systemImage: "flag.checkered")
                }
            } else {
                Button {
                    store.resumeDeal(deal.id)
                    choice = .current
                } label: {
                    Label("Возобновить", systemImage: "arrow.counterclockwise")
                }
            }
            Divider()
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Label("Удалить", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Действия")
    }

    @ViewBuilder
    private func sheetView(_ s: DealDetailSheet, deal: Deal) -> some View {
        switch s {
        case .visit:
            DealVisitSheet(dealId: deal.id)
        case .money:
            DealMoneySheet(dealId: deal.id)
        case .editEntry(let e):
            if e.kind == .visit {
                DealVisitSheet(dealId: deal.id, entry: e)
            } else {
                DealMoneySheet(dealId: deal.id, entry: e)
            }
        case .edit:
            NewDealSheet(editingId: deal.id)
        case .plan:
            DealBookPlanSheet(refKind: .deal, refId: deal.id, title: deal.title)
        }
    }
}

/// Строка записи: «10 дек · Выход 08:00–11:00 · заметка» / «+7 500 ₽».
struct DealEntryRow: View {
    private let entry: DealEntry

    init(entry: DealEntry) {
        self.entry = entry
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(Fmt.shortDay(entry.date))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(mainText)
                    .foregroundStyle(mainColor)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if entry.kind == .visit && entry.minutes > 0 {
                Text(Fmt.minutes(entry.minutes))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }

    private var mainText: String {
        switch entry.kind {
        case .visit:
            if entry.end == nil && entry.minutes == 0 {
                if let s = entry.start, s != s.startOfDay { return "Выход \(Fmt.time(s))" }
                return "Выход"
            }
            return "Выход \(Fmt.range(entry.start, entry.end))"
        case .money:
            return (entry.income ? "+" : "−") + Fmt.rub(entry.amount)
        }
    }

    private var mainColor: Color {
        switch entry.kind {
        case .visit: return .primary
        case .money: return entry.income ? .green : .primary
        }
    }
}
