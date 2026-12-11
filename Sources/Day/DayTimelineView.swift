import SwiftUI

/// Место пункта на шкале, если пункты пересекаются: дорожка и число дорожек.
struct DayLane {
    let index: Int
    let count: Int
}

/// Пропорциональная шкала дня (≈60 pt на час).
struct DayTimelineView: View {
    let day: Date
    let items: [PlanItem]
    let conflicts: Set<UUID>
    let gaps: [(start: Date, end: Date)]
    let isToday: Bool
    let onTap: (PlanItem) -> Void
    let onFill: (Date, Date) -> Void

    let hourHeight: CGFloat = 60
    let labelWidth: CGFloat = 44
    let topPad: CGFloat = 8
    let minBlockHeight: CGFloat = 22

    private var dayStart: Date { Calendar.current.startOfDay(for: day) }

    /// Минута от начала дня (0…1440).
    private func minuteOf(_ d: Date) -> Double {
        min(max(d.timeIntervalSince(dayStart) / 60, 0), 1440)
    }

    private var startHour: Int {
        let firsts = items.compactMap { $0.shownStart }.map { Int(minuteOf($0)) / 60 }
        return min(7, firsts.min() ?? 7)
    }

    private var endHour: Int {
        let lasts = items.compactMap { $0.shownEnd ?? $0.shownStart }.map { Int((minuteOf($0) / 60).rounded(.up)) }
        return min(24, max(23, lasts.max() ?? 23))
    }

    private func y(_ d: Date, startHour sh: Int) -> CGFloat {
        topPad + CGFloat((minuteOf(d) - Double(sh * 60)) / 60) * hourHeight
    }

    var body: some View {
        let sh = startHour
        let eh = endHour
        let lanes = laneLayout()
        let totalHeight = topPad * 2 + CGFloat(eh - sh) * hourHeight
        GeometryReader { geo in
            let contentX = labelWidth + 4
            let contentWidth = max(geo.size.width - contentX, 60)
            ZStack(alignment: .topLeading) {
                hoursLayer(sh: sh, eh: eh, width: geo.size.width)
                gapsLayer(sh: sh, contentX: contentX, contentWidth: contentWidth)
                itemsLayer(sh: sh, lanes: lanes, contentX: contentX, contentWidth: contentWidth)
                if isToday {
                    TimelineView(.periodic(from: .now, by: 60)) { ctx in
                        nowLine(ctx.date, sh: sh, eh: eh, width: geo.size.width)
                    }
                }
            }
            .frame(width: geo.size.width, height: totalHeight, alignment: .topLeading)
        }
        .frame(height: totalHeight)
    }

    // MARK: Слои

    private func hoursLayer(sh: Int, eh: Int, width: CGFloat) -> some View {
        ForEach(sh...eh, id: \.self) { h in
            HStack(spacing: 4) {
                Text(String(format: "%02d:00", h % 24))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: labelWidth - 4, alignment: .trailing)
                Rectangle()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(height: 0.5)
            }
            .frame(width: width, height: 14)
            .offset(y: topPad + CGFloat(h - sh) * hourHeight - 7)
        }
    }

    private func gapsLayer(sh: Int, contentX: CGFloat, contentWidth: CGFloat) -> some View {
        ForEach(Array(gaps.enumerated()), id: \.offset) { pair in
            let top = y(pair.element.start, startHour: sh)
            let height = max(y(pair.element.end, startHour: sh) - top, 18)
            gapView(pair.element.start, pair.element.end)
                .frame(width: contentWidth, height: height)
                .offset(x: contentX, y: top)
        }
    }

    private func itemsLayer(sh: Int, lanes: [UUID: DayLane], contentX: CGFloat, contentWidth: CGFloat) -> some View {
        ForEach(items) { item in
            if let s = item.shownStart {
                let lane = lanes[item.id] ?? DayLane(index: 0, count: 1)
                let top = y(s, startHour: sh)
                let bottom = y(item.shownEnd ?? s, startHour: sh)
                let w = contentWidth / CGFloat(max(lane.count, 1))
                block(item)
                    .frame(width: max(w - 2, 10), height: max(bottom - top, minBlockHeight))
                    .offset(x: contentX + w * CGFloat(lane.index), y: top)
            }
        }
    }

    @ViewBuilder
    private func nowLine(_ now: Date, sh: Int, eh: Int, width: CGFloat) -> some View {
        let m = minuteOf(now)
        if Calendar.current.isDate(now, inSameDayAs: day) && m >= Double(sh * 60) && m <= Double(eh * 60) {
            HStack(spacing: 0) {
                Text(Fmt.time(now))
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.red)
                    .frame(width: labelWidth - 2, alignment: .trailing)
                    .background(.background)
                Circle()
                    .fill(Color.red)
                    .frame(width: 7, height: 7)
                    .padding(.leading, 2)
                Rectangle()
                    .fill(Color.red)
                    .frame(height: 1.5)
            }
            .frame(width: width, height: 14)
            .offset(y: y(now, startHour: sh) - 7)
            .allowsHitTesting(false)
        }
    }

    // MARK: Элементы

    private func gapView(_ s: Date, _ e: Date) -> some View {
        HStack(spacing: 6) {
            Text("Свободно \(Fmt.range(s, e))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button("Заполнить") { onFill(s, e) }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }

    private func block(_ item: PlanItem) -> some View {
        let color = Palette.color(for: item)
        let faded = item.status != .planned
        let conflict = conflicts.contains(item.id)
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                if item.unexpected {
                    Image(systemName: "bolt.fill")
                        .font(.caption2)
                        .foregroundStyle(color)
                }
                if item.timeKind == .fixed {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(item.title)
                    .font(.footnote.weight(.semibold))
                    .strikethrough(item.status == .skipped)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if item.moveCount > 0 {
                    Text("↻\(item.moveCount)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if item.status == .done {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(color)
                }
            }
            Text(DayText.timeLine(item))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(color.opacity(faded ? 0.07 : 0.16))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(color.opacity(faded ? 0.4 : 1))
                .frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            if conflict {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.yellow, lineWidth: 2)
            }
        }
        .opacity(faded ? 0.65 : 1)
        .contentShape(Rectangle())
        .onTapGesture { onTap(item) }
    }

    // MARK: Пересечения — раскладка по дорожкам

    private func laneLayout() -> [UUID: DayLane] {
        var result: [UUID: DayLane] = [:]
        var cluster: [(id: UUID, lane: Int)] = []
        var laneEnds: [Double] = []
        var clusterEnd: Double = -1
        let minLen = Double(minBlockHeight / hourHeight) * 60

        for item in items {
            guard let s = item.shownStart else { continue }
            let a = minuteOf(s)
            let b = max(minuteOf(item.shownEnd ?? s), a + minLen)
            if a >= clusterEnd && !cluster.isEmpty {
                let n = max(laneEnds.count, 1)
                for c in cluster { result[c.id] = DayLane(index: c.lane, count: n) }
                cluster.removeAll()
                laneEnds.removeAll()
            }
            if let free = laneEnds.firstIndex(where: { $0 <= a }) {
                laneEnds[free] = b
                cluster.append((id: item.id, lane: free))
            } else {
                laneEnds.append(b)
                cluster.append((id: item.id, lane: laneEnds.count - 1))
            }
            clusterEnd = max(clusterEnd, b)
        }
        let n = max(laneEnds.count, 1)
        for c in cluster { result[c.id] = DayLane(index: c.lane, count: n) }
        return result
    }
}
