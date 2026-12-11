import SwiftUI

/// Какой лист открыт на экране «День».
enum DaySheet: Identifiable {
    case item(UUID)
    case reschedule(UUID)
    case add(Date?, Date?)
    case unexpected
    case closeDay(Date)
    case stopTimer(RunningTimer)

    var id: String {
        switch self {
        case .item(let id): return "item-\(id.uuidString)"
        case .reschedule(let id): return "move-\(id.uuidString)"
        case .add(let s, let e): return "add-\(s?.timeIntervalSince1970 ?? 0)-\(e?.timeIntervalSince1970 ?? 0)"
        case .unexpected: return "unexpected"
        case .closeDay(let d): return "close-\(d.timeIntervalSince1970)"
        case .stopTimer(let t): return "stop-\(t.start.timeIntervalSince1970)"
        }
    }
}

/// Вкладка «День»: план дня шкалой или списком.
struct DayView: View {
    @Environment(AppStore.self) private var store
    @AppStorage("dayViewMode") private var mode: String = "timeline"
    @State private var day: Date = Calendar.current.startOfDay(for: Date())
    @State private var sheet: DaySheet? = nil

    init() {}

    private var isToday: Bool { Calendar.current.isDateInToday(day) }
    private var isTimeline: Bool { mode != "list" }

    var body: some View {
        let conf = store.conflicts(on: day)
        NavigationStack {
            List {
                headerSection
                bannerSection
                if isToday { nowSection }
                if isTimeline {
                    anytimeSection(conf)
                    timelineSection(conf)
                } else {
                    listSection(conf)
                    anytimeSection(conf)
                }
                closeSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Fmt.dayTitle(day))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sheet = .add(nil, nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Добавить пункт")
                }
            }
            .safeAreaInset(edge: .bottom) { unexpectedButton }
            .sheet(item: $sheet) { s in
                sheetContent(s)
            }
        }
    }

    // MARK: Шапка

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                if Fmt.dayTitle(day) != Fmt.full(day) {
                    Text(Fmt.full(day))
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button {
                        shiftDay(-1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Предыдущий день")
                    Button("Сегодня") { day = Calendar.current.startOfDay(for: Date()) }
                        .disabled(isToday)
                    Button("Завтра") { day = Calendar.current.startOfDay(for: Date()).adding(days: 1) }
                        .disabled(Calendar.current.isDateInTomorrow(day))
                    Spacer()
                    Button {
                        shiftDay(1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .accessibilityLabel("Следующий день")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Picker("Вид", selection: $mode) {
                    Text("Шкала").tag("timeline")
                    Text("Список").tag("list")
                }
                .pickerStyle(.segmented)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 4, trailing: 4))
        }
    }

    private func shiftDay(_ n: Int) {
        day = Calendar.current.startOfDay(for: day.adding(days: n))
    }

    // MARK: Незакрытые дни

    @ViewBuilder
    private var bannerSection: some View {
        let past = store.unclosedPastDays()
        if !past.isEmpty {
            Section {
                ForEach(past, id: \.self) { d in
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                        Text("Не закрыт день: \(Fmt.dayMonth(d))")
                        Spacer(minLength: 4)
                        Button("Закрыть") { sheet = .closeDay(d) }
                            .buttonStyle(.borderless)
                            .fontWeight(.semibold)
                    }
                }
            }
        }
    }

    // MARK: Сейчас

    private var nowSection: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                DayNowCard(now: ctx.date,
                           onStop: { t in sheet = .stopTimer(t) },
                           onMove: { id in sheet = .reschedule(id) },
                           onOpen: { id in sheet = .item(id) })
            }
        }
    }

    // MARK: Когда получится

    @ViewBuilder
    private func anytimeSection(_ conf: Set<UUID>) -> some View {
        let list = store.anytimeItems(on: day)
        if !list.isEmpty {
            Section {
                ForEach(list) { item in
                    itemRow(item, conflicts: conf)
                }
            } header: {
                Text("Когда получится · \(list.count)")
            }
        }
    }

    // MARK: Шкала

    private func timelineSection(_ conf: Set<UUID>) -> some View {
        let timed = store.timedItems(on: day)
        let emptyDay = timed.isEmpty && store.anytimeItems(on: day).isEmpty
        return Section {
            if emptyDay {
                Text("Плана на этот день пока нет. Пункт добавляется кнопкой «+».")
                    .foregroundStyle(.secondary)
            }
            DayTimelineView(day: day,
                            items: timed,
                            conflicts: conf,
                            gaps: store.freeGaps(on: day),
                            isToday: isToday,
                            onTap: { item in sheet = .item(item.id) },
                            onFill: { s, e in sheet = .add(s, e) })
                .listRowInsets(EdgeInsets(top: 8, leading: 6, bottom: 8, trailing: 10))
        }
    }

    // MARK: Список

    private func listSection(_ conf: Set<UUID>) -> some View {
        let entries = listEntries()
        return Section {
            if entries.isEmpty {
                Text("Пунктов с временем нет. Пункт добавляется кнопкой «+».")
                    .foregroundStyle(.secondary)
            }
            ForEach(entries) { entry in
                switch entry.kind {
                case .item(let item):
                    itemRow(item, conflicts: conf)
                case .gap(let s, let e):
                    DayGapRow(start: s, end: e) { sheet = .add(s, e) }
                }
            }
        }
    }

    private func listEntries() -> [DayListEntry] {
        var result: [DayListEntry] = store.timedItems(on: day).map {
            DayListEntry(id: $0.id.uuidString, kind: .item($0), sortKey: $0.shownStart ?? day, isGap: false)
        }
        for g in store.freeGaps(on: day) {
            result.append(DayListEntry(id: "gap-\(g.start.timeIntervalSince1970)", kind: .gap(g.start, g.end),
                                       sortKey: g.start, isGap: true))
        }
        return result.sorted { a, b in
            if a.sortKey != b.sortKey { return a.sortKey < b.sortKey }
            return !a.isGap && b.isGap
        }
    }

    private func itemRow(_ item: PlanItem, conflicts: Set<UUID>) -> some View {
        DayItemRow(item: item, conflict: conflicts.contains(item.id))
            .contentShape(Rectangle())
            .onTapGesture { sheet = .item(item.id) }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                if item.isOpen {
                    Button {
                        store.completeAsPlanned(item.id)
                    } label: {
                        Label("Готово", systemImage: "checkmark")
                    }
                    .tint(.green)
                } else {
                    Button {
                        store.reopen(item.id)
                    } label: {
                        Label("Вернуть", systemImage: "arrow.uturn.backward")
                    }
                    .tint(.gray)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if item.isOpen {
                    Button {
                        store.skip(item.id)
                    } label: {
                        Label("Пропустить", systemImage: "forward")
                    }
                    .tint(.gray)
                    Button {
                        sheet = .reschedule(item.id)
                    } label: {
                        Label("Перенести", systemImage: "clock.arrow.circlepath")
                    }
                    .tint(.orange)
                }
            }
    }

    // MARK: Закрыть день

    @ViewBuilder
    private var closeSection: some View {
        if store.isClosed(day) {
            Section {
                HStack {
                    Label("День закрыт", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Spacer(minLength: 4)
                    Button("Открыть заново") { store.reopenDay(day) }
                        .buttonStyle(.borderless)
                }
                summaryRow
            }
        } else if store.dayCanClose(day) {
            Section {
                summaryRow
                Button {
                    sheet = .closeDay(day)
                } label: {
                    Text("Закрыть день")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
    }

    private var summaryRow: some View {
        let s = store.summary(of: day)
        return Text("Сделано \(s.done) из \(s.total) · Свободно \(Fmt.minutes(s.freeMinutes))")
            .foregroundStyle(.secondary)
    }

    // MARK: ⚡ Неожиданное

    private var unexpectedButton: some View {
        Button {
            sheet = .unexpected
        } label: {
            Label("Неожиданное", systemImage: "bolt.fill")
                .font(.headline)
                .padding(.horizontal, 12)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 3)
        .padding(.bottom, 8)
    }

    // MARK: Листы

    @ViewBuilder
    private func sheetContent(_ s: DaySheet) -> some View {
        switch s {
        case .item(let id):
            DayItemSheet(itemId: id)
        case .reschedule(let id):
            NavigationStack {
                if let item = store.planItem(id) {
                    DayRescheduleForm(item: item, onFinish: { sheet = nil })
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Отмена") { sheet = nil }
                            }
                        }
                } else {
                    Text("Пункт не найден").foregroundStyle(.secondary)
                }
            }
            .presentationDetents([.medium, .large])
        case .add(let st, let en):
            DayAddItemSheet(day: day, presetStart: st, presetEnd: en)
        case .unexpected:
            UnexpectedSheet()
        case .closeDay(let d):
            CloseDaySheet(day: d)
        case .stopTimer(let t):
            TimerStopSheet(timer: t)
        }
    }
}

// MARK: - Строка списка

struct DayListEntry: Identifiable {
    enum Kind {
        case item(PlanItem)
        case gap(Date, Date)
    }
    let id: String
    let kind: Kind
    let sortKey: Date
    let isGap: Bool
}

/// Пункт плана в списке.
struct DayItemRow: View {
    let item: PlanItem
    var conflict: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Palette.color(for: item))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if item.unexpected {
                        Image(systemName: "bolt.fill")
                            .font(.caption)
                            .foregroundStyle(Palette.unexpected)
                    }
                    Text(item.title)
                        .font(.body.weight(.medium))
                        .strikethrough(item.status == .skipped)
                        .lineLimit(2)
                }
                Text(DayText.timeLine(item))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if item.timeKind == .fixed {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if item.moveCount > 0 {
                Text("↻\(item.moveCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            statusIcon
        }
        .padding(.vertical, 2)
        .opacity(item.isOpen ? 1 : 0.55)
        .overlay {
            if conflict {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.yellow, lineWidth: 2)
                    .padding(-4)
            }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch item.status {
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .skipped:
            Image(systemName: "xmark.circle").foregroundStyle(.secondary)
        case .planned:
            EmptyView()
        }
    }
}

/// Свободный промежуток в списке.
struct DayGapRow: View {
    let start: Date
    let end: Date
    let onFill: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.range(start, end))
                    .font(.subheadline)
                Text("Свободно")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Заполнить", action: onFill)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(8)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
    }
}

// MARK: - Карточка «Сейчас»

struct DayNowCard: View {
    @Environment(AppStore.self) private var store
    let now: Date
    let onStop: (RunningTimer) -> Void
    let onMove: (UUID) -> Void
    let onOpen: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let t = store.timer {
                badge("Идёт таймер", color: .red)
                Text(t.title)
                    .font(.title2.bold())
                    .lineLimit(2)
                Text("с \(Fmt.time(t.start)) · \(Fmt.minutes(DayTime.minutesBetween(t.start, now)))")
                    .foregroundStyle(.secondary)
                Button {
                    onStop(t)
                } label: {
                    Label("Стоп", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else if let cur = store.currentOrNext(now: now) {
                if cur.isNow {
                    badge("Сейчас", color: Palette.accent)
                } else {
                    badge("Свободно до \(Fmt.time(cur.item.plannedStart))", color: .gray)
                }
                Text(cur.item.title)
                    .font(.title2.bold())
                    .lineLimit(2)
                    .onTapGesture { onOpen(cur.item.id) }
                Text(Fmt.range(cur.item.plannedStart, cur.item.plannedEnd))
                    .foregroundStyle(.secondary)
                Text(hint(cur.item, isNow: cur.isNow))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button {
                        store.completeAsPlanned(cur.item.id)
                    } label: {
                        Text("Готово").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        onMove(cur.item.id)
                    } label: {
                        Text("Перенести").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            } else {
                badge("Свободно", color: .gray)
                Text("На сегодня больше ничего по времени")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func hint(_ item: PlanItem, isNow: Bool) -> String {
        if isNow, let e = item.plannedEnd {
            return "осталось \(Fmt.minutes(DayTime.minutesBetween(now, e)))"
        }
        if !isNow, let s = item.plannedStart {
            return "начало через \(Fmt.minutes(DayTime.minutesBetween(now, s)))"
        }
        return ""
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}
