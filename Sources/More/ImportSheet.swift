import SwiftUI
import UniformTypeIdentifiers

// MARK: - Лист импорта
//
// Открывается двумя путями: файл .json открыт через «Поделиться → приложение»
// (RootView, router.pendingImport) и кнопка «Импорт из файла» во вкладке «Ещё».
// Импорт только добавляет данные — см. AppStore.makeImportPreview / applyImport.

struct ImportSheet: View {
    let url: URL

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var phase: ImportPhase = .loading

    private enum ImportPhase {
        case loading
        case ready(AppStore.ImportPreview)
        case failed(String)
        case done(String)
    }

    init(url: URL) {
        self.url = url
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Импорт из файла")
                .navigationBarTitleDisplayMode(.large)
        }
        .onAppear(perform: loadIfNeeded)
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            ProgressView("Чтение файла…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ContentUnavailableView {
                Label("Не удалось прочитать файл", systemImage: "exclamationmark.triangle")
            } description: {
                Text(url.lastPathComponent + "\n\n" + message)
            } actions: {
                Button("Закрыть") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        case .ready(let preview):
            previewList(preview)
        case .done(let summary):
            ContentUnavailableView {
                Label("Добавлено", systemImage: "checkmark.circle.fill")
            } description: {
                Text(summary)
            } actions: {
                Button("Готово") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func previewList(_ preview: AppStore.ImportPreview) -> some View {
        List {
            Section {
                if preview.lines.isEmpty {
                    Text("В файле нет данных для добавления.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(preview.lines) { line in
                        ImportLineRow(line: line)
                    }
                }
            } header: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(url.lastPathComponent)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text(preview.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .textCase(nil)
                .padding(.bottom, 6)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button {
                    store.applyImport(preview)
                    phase = .done(doneText(preview.summary))
                } label: {
                    Text("Добавить")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(preview.lines.isEmpty)

                Button("Отмена") { dismiss() }
                    .padding(.vertical, 8)
            }
            .padding(.horizontal)
            .padding(.top, 10)
            .background(.bar)
        }
    }

    /// «Будет добавлено — книг: 2» → «Добавлено — книг: 2».
    private func doneText(_ summary: String) -> String {
        summary.replacingOccurrences(of: "Будет добавлено", with: "Добавлено")
    }

    private func loadIfNeeded() {
        guard case .loading = phase else { return }
        do {
            let raw = try ImportFileReader.loadChecked(url)
            phase = .ready(try store.makeImportPreview(raw))
        } catch {
            phase = .failed(ImportFileReader.describe(error))
        }
    }
}

/// Строка предпросмотра: новое — с галочкой, существующее — серое с меткой «уже есть».
private struct ImportLineRow: View {
    let line: AppStore.ImportLine

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: line.isNew ? "checkmark.square.fill" : "checkmark.square")
                .font(.title3)
                .foregroundStyle(line.isNew ? Palette.accent : Color.secondary)
            Text(shownText)
                .foregroundStyle(line.isNew ? Color.primary : Color.secondary)
            Spacer(minLength: 4)
            if !line.isNew {
                Text("уже есть")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.15), in: Capsule())
            }
        }
    }

    /// Для существующего убираем «— уже есть» из текста: это показывает метка справа.
    private var shownText: String {
        line.isNew ? line.text : line.text.replacingOccurrences(of: " — уже есть", with: "")
    }
}

// MARK: - Чтение файла и понятные ошибки (общее для импорта и восстановления)

enum ImportFileError: LocalizedError {
    case unreadable(String)
    case notJSON
    case notObject
    case wrongFormat(String)
    case noData

    var errorDescription: String? {
        switch self {
        case .unreadable(let why): return why
        case .notJSON: return "это не JSON — возможно, файл обрезан или в нём лишний текст."
        case .notObject: return "в корне файла должен быть объект { … }."
        case .wrongFormat(let f): return "указан формат «\(f)», а нужен «slavik-planner»."
        case .noData: return "в файле нет ни одного раздела приложения (books, deals, planItems и др.)."
        }
    }
}

enum ImportFileReader {
    /// Разделы корня файла, которые понимает приложение.
    private static let knownKeys = ["deals", "entries", "books", "collections", "notes", "sessions", "planItems", "closedDays", "timer"]

    /// Читает файл (с доступом к security-scoped ресурсу, если он нужен) и проверяет,
    /// что это файл приложения, а не чужой JSON.
    static func loadChecked(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let raw: Data
        do {
            raw = try Data(contentsOf: url)
        } catch {
            throw ImportFileError.unreadable(error.localizedDescription)
        }
        try checkFormat(raw)
        return raw
    }

    private static func checkFormat(_ raw: Data) throws {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: raw)
        } catch {
            throw ImportFileError.notJSON
        }
        guard let dict = object as? [String: Any] else { throw ImportFileError.notObject }
        if let format = dict["format"] as? String {
            if format != "slavik-planner" { throw ImportFileError.wrongFormat(format) }
        } else if !knownKeys.contains(where: { dict[$0] != nil }) {
            throw ImportFileError.noData
        }
    }

    /// Текст ошибки для человека.
    static func describe(_ error: Error) -> String {
        if case .unreadable(let why)? = error as? ImportFileError {
            return "Не удалось открыть файл: \(why)"
        }
        return "Файл не похож на файл приложения: " + detail(error)
    }

    private static func detail(_ error: Error) -> String {
        if let e = error as? ImportFileError { return e.errorDescription ?? "" }
        guard let e = error as? DecodingError else { return error.localizedDescription }
        switch e {
        case .dataCorrupted(let c):
            return place(c) + c.debugDescription
        case .keyNotFound(let key, let c):
            return place(c) + "нет обязательного поля «\(key.stringValue)»."
        case .typeMismatch(_, let c):
            return place(c) + "значение неверного типа."
        case .valueNotFound(_, let c):
            return place(c) + "пустое значение."
        @unknown default:
            return e.localizedDescription
        }
    }

    /// «в books[2].status: »
    private static func place(_ c: DecodingError.Context) -> String {
        var path = ""
        for key in c.codingPath {
            if let i = key.intValue {
                path += "[\(i)]"
            } else {
                path += (path.isEmpty ? "" : ".") + key.stringValue
            }
        }
        return path.isEmpty ? "" : "в \(path): "
    }
}
