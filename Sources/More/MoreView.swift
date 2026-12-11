import SwiftUI
import UniformTypeIdentifiers

// MARK: - Вкладка «Ещё»: выгрузка, импорт, восстановление, сводка, о приложении

struct MoreView: View {
    @Environment(AppStore.self) private var store

    @State private var exportURL: URL? = nil
    @State private var exportError: String? = nil

    @State private var pickerTarget: MorePickerTarget = .importFile
    @State private var showPicker = false
    @State private var sheet: MoreSheet? = nil
    @State private var pickError: String? = nil

    var body: some View {
        NavigationStack {
            List {
                dataSection
                summarySection
                claudeSection
                aboutSection
            }
            .navigationTitle("Ещё")
            .onAppear(perform: prepareExport)
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.json]) { result in
                handlePicked(result)
            }
            .sheet(item: $sheet, onDismiss: prepareExport) { s in
                switch s {
                case .importFile(let url):
                    ImportSheet(url: url)
                case .restore(let request):
                    MoreRestoreSheet(request: request)
                }
            }
            .alert("Не удалось открыть файл", isPresented: Binding(
                get: { pickError != nil },
                set: { if !$0 { pickError = nil } })
            ) {
                Button("Понятно", role: .cancel) {}
            } message: {
                Text(pickError ?? "")
            }
        }
    }

    // MARK: Разделы

    private var dataSection: some View {
        Section {
            if let url = exportURL {
                ShareLink(item: url) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Выгрузить все данные")
                            Text(url.lastPathComponent)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            } else if let exportError {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Не удалось подготовить файл")
                    Text(exportError)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button(action: prepareExport) {
                    Label("Подготовить файл ещё раз", systemImage: "arrow.clockwise")
                }
            } else {
                Button(action: prepareExport) {
                    Label("Подготовить файл", systemImage: "doc.badge.arrow.up")
                }
            }

            Button {
                pick(.importFile)
            } label: {
                Label("Импорт из файла", systemImage: "square.and.arrow.down")
            }

            Button {
                pick(.restore)
            } label: {
                Label("Восстановить из копии", systemImage: "clock.arrow.circlepath")
            }
        } header: {
            Text("Данные")
        } footer: {
            Text("Файл можно отправить Claude для разбора. Импорт только добавляет — существующие данные не стираются. Восстановление из копии заменяет всё.")
        }
    }

    private var summarySection: some View {
        Section("Сводка") {
            MoreCountRow(title: "Дела активные", value: store.activeDeals.count)
            MoreCountRow(title: "Дела завершённые", value: store.finishedDeals.count)
            MoreCountRow(title: "Записи по делам", value: store.data.entries.count)
            MoreCountRow(title: "Книги", value: store.data.books.count)
            MoreCountRow(title: "Подборки", value: store.data.collections.count)
            MoreCountRow(title: "Заметки к книгам", value: store.data.notes.count)
            MoreCountRow(title: "Чтения", value: store.data.sessions.count)
            MoreCountRow(title: "Пункты плана", value: store.data.planItems.count)
        }
    }

    private var claudeSection: some View {
        Section("Как получить файл от Claude") {
            Label("Обсудите с Claude, что добавить: книги, дела, план на день.", systemImage: "1.circle")
            Label("Claude пришлёт файл .json.", systemImage: "2.circle")
            Label("Нажмите на файл → «Поделиться» → это приложение.", systemImage: "3.circle")
            Label("Или сохраните файл в «Файлы» и нажмите «Импорт из файла».", systemImage: "4.circle")
            Text("Перед добавлением будет показано, что именно добавится.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var aboutSection: some View {
        Section("О приложении") {
            LabeledContent("Версия", value: appVersion)
            Text("Альфа-версия")
                .foregroundStyle(.secondary)
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        if let build = info?["CFBundleVersion"] as? String {
            return "\(version) (\(build))"
        }
        return version
    }

    // MARK: Действия

    private func prepareExport() {
        do {
            exportURL = try store.exportFileURL()
            exportError = nil
        } catch {
            exportURL = nil
            exportError = error.localizedDescription
        }
    }

    private func pick(_ target: MorePickerTarget) {
        pickerTarget = target
        showPicker = true
    }

    private func handlePicked(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            pickError = error.localizedDescription
        case .success(let url):
            switch pickerTarget {
            case .importFile:
                present(.importFile(url))
            case .restore:
                do {
                    let raw = try ImportFileReader.loadChecked(url)
                    let incoming = try JSONCoding.decoder.decode(AppData.self, from: raw)
                    present(.restore(MoreRestoreRequest(fileName: url.lastPathComponent, raw: raw, incoming: incoming)))
                } catch {
                    pickError = ImportFileReader.describe(error)
                }
            }
        }
    }

    /// Лист показываем с небольшой задержкой — после того как закроется окно выбора файла.
    private func present(_ s: MoreSheet) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            sheet = s
        }
    }
}

// MARK: - Вспомогательные типы

private enum MorePickerTarget {
    case importFile
    case restore
}

private enum MoreSheet: Identifiable {
    case importFile(URL)
    case restore(MoreRestoreRequest)

    var id: String {
        switch self {
        case .importFile(let url): return "import-" + url.absoluteString
        case .restore(let request): return "restore-" + request.id.uuidString
        }
    }
}

private struct MoreRestoreRequest: Identifiable {
    let id = UUID()
    let fileName: String
    let raw: Data
    let incoming: AppData
}

private struct MoreCountRow: View {
    let title: String
    let value: Int

    var body: some View {
        LabeledContent(title, value: "\(value)")
    }
}

/// «дел: 3 · книг: 12 · подборок: 2 · пунктов плана: 40 · записей: 25»
private func moreCountsLine(_ d: AppData) -> String {
    let parts = [
        "дел: \(d.deals.count)",
        "записей по делам: \(d.entries.count)",
        "книг: \(d.books.count)",
        "подборок: \(d.collections.count)",
        "заметок: \(d.notes.count)",
        "чтений: \(d.sessions.count)",
        "пунктов плана: \(d.planItems.count)",
    ]
    return parts.joined(separator: " · ")
}

// MARK: - Восстановление из копии

/// Полная замена данных. Перед заменой текущие данные сохраняются во временный файл,
/// который можно выгрузить, чтобы ничего не потерять.
private struct MoreRestoreSheet: View {
    let request: MoreRestoreRequest

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var backupURL: URL? = nil
    @State private var backupError: String? = nil
    @State private var askConfirm = false
    @State private var failure: String? = nil
    @State private var done = false

    var body: some View {
        NavigationStack {
            Group {
                if done {
                    doneView
                } else {
                    form
                }
            }
            .navigationTitle("Восстановление")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear(perform: makeBackup)
    }

    private var form: some View {
        List {
            Section {
                Text(request.fileName)
                    .font(.headline)
                Text(moreCountsLine(request.incoming))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Файл копии")
            }

            Section {
                if let backupURL {
                    ShareLink(item: backupURL) {
                        Label("Сначала сохранить текущие данные", systemImage: "square.and.arrow.up")
                    }
                } else if let backupError {
                    Text("Не удалось подготовить копию текущих данных: \(backupError)")
                        .foregroundStyle(.red)
                } else {
                    ProgressView()
                }
            } header: {
                Text("Шаг 1. Текущие данные")
            } footer: {
                Text("Сейчас в приложении: \(moreCountsLine(store.data)). Копию можно сохранить в «Файлы» или отправить себе — на случай, если понадобится вернуть.")
            }

            Section {
                Button(role: .destructive) {
                    askConfirm = true
                } label: {
                    Label("Заменить все данные", systemImage: "arrow.triangle.2.circlepath")
                }
            } header: {
                Text("Шаг 2. Замена")
            } footer: {
                Text("Все текущие данные будут заменены данными из файла. Отменить нельзя.")
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Отмена") { dismiss() }
            }
        }
        .alert("Заменить все данные?", isPresented: $askConfirm) {
            Button("Заменить", role: .destructive, action: replace)
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Все текущие данные будут заменены данными из файла. Отменить нельзя.")
        }
        .alert("Не удалось восстановить", isPresented: Binding(
            get: { failure != nil },
            set: { if !$0 { failure = nil } })
        ) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private var doneView: some View {
        ContentUnavailableView {
            Label("Данные восстановлены", systemImage: "checkmark.circle.fill")
        } description: {
            Text("Из файла \(request.fileName).")
        } actions: {
            if let backupURL {
                ShareLink(item: backupURL) {
                    Label("Сохранить прежние данные", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
            Button("Готово") { dismiss() }
                .buttonStyle(.borderedProminent)
        }
    }

    private func makeBackup() {
        guard backupURL == nil, backupError == nil else { return }
        do {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd_HH-mm"
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("planner-before-restore-\(f.string(from: Date())).json")
            try store.exportData().write(to: url, options: [.atomic])
            backupURL = url
        } catch {
            backupError = error.localizedDescription
        }
    }

    private func replace() {
        do {
            try store.replaceAll(with: request.raw)
            done = true
        } catch {
            failure = ImportFileReader.describe(error)
        }
    }
}
