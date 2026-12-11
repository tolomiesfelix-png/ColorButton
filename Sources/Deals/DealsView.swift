import SwiftUI

/// Вкладка «Дела»: активные сверху, завершённые — в сворачиваемом блоке ниже.
struct DealsView: View {
    @Environment(AppStore.self) private var store
    @State private var showNew = false
    @State private var showFinished = false
    @State private var visitTarget: DealSheetRef? = nil
    @State private var moneyTarget: DealSheetRef? = nil

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Дела")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showNew = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Новое дело")
                    }
                }
                .navigationDestination(for: DealRoute.self) { route in
                    DealDetailView(dealId: route.id)
                }
                .sheet(isPresented: $showNew) {
                    NewDealSheet()
                }
                .sheet(item: $visitTarget) { ref in
                    DealVisitSheet(dealId: ref.dealId)
                }
                .sheet(item: $moneyTarget) { ref in
                    DealMoneySheet(dealId: ref.dealId)
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.data.deals.isEmpty {
            ContentUnavailableView {
                Label("Дел пока нет", systemImage: "checklist")
            } description: {
                Text("Дело — то, чем занимаетесь какое-то время: подработка, помощь знакомому, проект. Отмечайте выходы и деньги — статистика посчитается сама.")
            } actions: {
                Button("Добавить дело") { showNew = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            dealsList
        }
    }

    private var dealsList: some View {
        let active = store.activeDeals
        let finished = store.finishedDeals
        return List {
            Section {
                if active.isEmpty {
                    Text("Активных дел нет")
                        .foregroundStyle(.secondary)
                }
                ForEach(active) { deal in
                    NavigationLink(value: DealRoute(id: deal.id)) {
                        DealRow(deal: deal)
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            visitTarget = DealSheetRef(dealId: deal.id)
                        } label: {
                            Label("+ Выход", systemImage: "plus")
                        }
                        .tint(.green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            moneyTarget = DealSheetRef(dealId: deal.id)
                        } label: {
                            Label("+ Деньги", systemImage: "banknote")
                        }
                        .tint(Palette.accent)
                    }
                }
            } header: {
                Text("Активные")
            }

            if !finished.isEmpty {
                Section {
                    Button {
                        withAnimation { showFinished.toggle() }
                    } label: {
                        HStack {
                            Text("Завершённые (\(finished.count))")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(showFinished ? 180 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    if showFinished {
                        ForEach(finished) { deal in
                            NavigationLink(value: DealRoute(id: deal.id)) {
                                DealRow(deal: deal)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

/// Строка дела в списке.
struct DealRow: View {
    @Environment(AppStore.self) private var store
    private let deal: Deal

    init(deal: Deal) {
        self.deal = deal
    }

    var body: some View {
        let stats = store.stats(dealId: deal.id, period: deal.currentPeriod)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if deal.unexpected {
                    Image(systemName: "bolt.fill")
                        .foregroundStyle(Palette.unexpected)
                        .font(.subheadline)
                }
                Text(deal.title)
                    .font(.headline)
            }
            if !deal.tags.isEmpty {
                DealFlowLayout(spacing: 6) {
                    ForEach(deal.tags, id: \.self) { tag in
                        DealChip(text: tag)
                    }
                }
            }
            summary(stats)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func summary(_ s: DealStats) -> Text {
        var main = Fmt.units(s.visits, deal.unit)
        if s.income > 0 { main += " · +" + Fmt.rub(s.income) }
        if s.expense > 0 { main += " · −" + Fmt.rub(s.expense) }
        if !deal.isActive, let end = deal.currentPeriod?.end {
            main += " · завершено " + Fmt.shortDay(end)
        }
        var text = Text(main)
        let showUnpaid = s.unpaid > 0 && (!s.payouts.isEmpty || store.dealHasIncome(deal.id))
        if showUnpaid {
            text = text + Text(" · \(s.unpaid) без оплаты").foregroundColor(.orange)
        }
        return text
    }
}
