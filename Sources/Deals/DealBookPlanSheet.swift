import SwiftUI

/// Лист «В план» для дела или книги: день, время с–по или «Когда получится», вид времени.
struct DealBookPlanSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let refKind: PlanRefKind
    private let refId: UUID
    private let title: String

    @State private var dayChoice: DealPlanDay
    @State private var otherDay: Date
    @State private var anytime = false
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var timeKind: TimeKind = .flexible

    init(refKind: PlanRefKind, refId: UUID, title: String) {
        self.refKind = refKind
        self.refId = refId
        self.title = title
        let now = Date()
        let hour = Calendar.current.component(.hour, from: now)
        let evening = hour >= 18
        _dayChoice = State(initialValue: evening ? .tomorrow : .today)
        _otherDay = State(initialValue: now.adding(days: 2))
        let startHour = evening ? 9 : min(hour + 1, 22)
        let s = now.at(hour: startHour)
        _startTime = State(initialValue: s)
        _endTime = State(initialValue: s.adding(minutes: 60))
    }

    private var chosenDay: Date {
        switch dayChoice {
        case .today: return Date().startOfDay
        case .tomorrow: return Date().adding(days: 1).startOfDay
        case .other: return otherDay.startOfDay
        }
    }

    private var plannedStart: Date { chosenDay.withTime(of: startTime) }
    private var plannedEnd: Date { chosenDay.withTime(of: endTime) }
    private var timeIsValid: Bool { anytime || plannedEnd > plannedStart }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(title, systemImage: refKind == .book ? "book" : "checklist")
                        .font(.headline)
                }
                Section {
                    Picker("День", selection: $dayChoice) {
                        ForEach(DealPlanDay.allCases) { d in
                            Text(d.title).tag(d)
                        }
                    }
                    .pickerStyle(.segmented)
                    if dayChoice == .other {
                        DatePicker("Дата", selection: $otherDay, in: Date().startOfDay..., displayedComponents: .date)
                    }
                } header: {
                    Text("День")
                } footer: {
                    Text(Fmt.dayTitle(chosenDay))
                }
                Section {
                    Toggle("Когда получится", isOn: $anytime)
                    if !anytime {
                        DatePicker("С", selection: $startTime, displayedComponents: .hourAndMinute)
                        DatePicker("По", selection: $endTime, displayedComponents: .hourAndMinute)
                        Picker("Вид времени", selection: $timeKind) {
                            Text(TimeKind.flexible.title).tag(TimeKind.flexible)
                            Text(TimeKind.fixed.title).tag(TimeKind.fixed)
                        }
                    }
                } header: {
                    Text("Время")
                } footer: {
                    if !timeIsValid {
                        Text("Конец должен быть позже начала.")
                            .foregroundColor(.orange)
                    } else if !anytime {
                        Text(timeKind == .fixed
                             ? "Жёсткое время не сдвигается при переносах."
                             : "Гибкое время может сдвигаться, если что-то налезет.")
                    }
                }
            }
            .navigationTitle("В план")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить") { save() }
                        .disabled(!timeIsValid)
                }
            }
            .onChange(of: startTime) { oldValue, newValue in
                // Сохраняем длительность при сдвиге начала.
                endTime = endTime.addingTimeInterval(newValue.timeIntervalSince(oldValue))
            }
        }
    }

    private func save() {
        guard timeIsValid else { return }
        if anytime {
            store.addPlanItem(day: chosenDay, title: title, refKind: refKind, refId: refId,
                              timeKind: .anytime, start: nil, end: nil)
        } else {
            store.addPlanItem(day: chosenDay, title: title, refKind: refKind, refId: refId,
                              timeKind: timeKind, start: plannedStart, end: plannedEnd)
        }
        dismiss()
    }
}

enum DealPlanDay: String, CaseIterable, Identifiable, Hashable {
    case today, tomorrow, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: return "Сегодня"
        case .tomorrow: return "Завтра"
        case .other: return "Другой день"
        }
    }
}
