import SwiftUI

// MARK: - Новая книга / изменить книгу

struct NewBookSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let editingId: UUID?
    private let presetCollectionId: UUID?

    @State private var title = ""
    @State private var author = ""
    @State private var status: BookStatus = .want
    @State private var selected: Set<UUID> = []
    @State private var newCollectionName = ""
    @State private var loaded = false

    init(editingId: UUID? = nil, presetCollectionId: UUID? = nil) {
        self.editingId = editingId
        self.presetCollectionId = presetCollectionId
    }

    private var isEditing: Bool { editingId != nil }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $title)
                    TextField("Автор", text: $author)
                }
                Section {
                    Picker("Статус", selection: $status) {
                        ForEach(BookStatus.allCases) { s in
                            Text(s.title).tag(s)
                        }
                    }
                }
                Section {
                    BookCollectionChecklist(selected: $selected, newName: $newCollectionName)
                } header: {
                    Text("Подборки")
                } footer: {
                    Text("Одна книга может быть в нескольких подборках.")
                }
            }
            .navigationTitle(isEditing ? "Изменить книгу" : "Новая книга")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Сохранить" : "Добавить") { save() }
                        .disabled(trimmedTitle.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id = editingId, let book = store.book(id) {
            title = book.title
            author = book.author
            status = book.status
            selected = Set(store.collectionsContaining(id).map { $0.id })
        } else if let cid = presetCollectionId {
            selected = [cid]
        }
    }

    private func save() {
        let name = trimmedTitle
        guard !name.isEmpty else { return }
        let who = author.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = editingId {
            if var book = store.book(id) {
                book.title = name
                book.author = who
                book.status = status
                store.updateBook(book)
                store.syncBookCollections(bookId: id, selected: selected)
            }
        } else {
            let existing = Set(store.data.collections.map { $0.id })
            store.addBook(title: name, author: who, status: status,
                          collectionIds: Array(selected.intersection(existing)))
        }
        dismiss()
    }
}

// MARK: - Подборки книги (из карточки)

struct BookCollectionsSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let bookId: UUID

    @State private var selected: Set<UUID> = []
    @State private var newCollectionName = ""
    @State private var loaded = false

    init(bookId: UUID) {
        self.bookId = bookId
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    BookCollectionChecklist(selected: $selected, newName: $newCollectionName)
                }
            }
            .navigationTitle("Подборки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        store.syncBookCollections(bookId: bookId, selected: selected)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                selected = Set(store.collectionsContaining(bookId).map { $0.id })
            }
        }
    }
}

/// Список подборок с галочками и поле «Новая подборка» (создаётся сразу и отмечается).
struct BookCollectionChecklist: View {
    @Environment(AppStore.self) private var store
    @Binding private var selected: Set<UUID>
    @Binding private var newName: String

    init(selected: Binding<Set<UUID>>, newName: Binding<String>) {
        self._selected = selected
        self._newName = newName
    }

    private var trimmed: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ForEach(store.collections) { c in
            Button {
                if selected.contains(c.id) {
                    selected.remove(c.id)
                } else {
                    selected.insert(c.id)
                }
            } label: {
                HStack {
                    Text(c.name)
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: selected.contains(c.id) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected.contains(c.id) ? Palette.accent : Color.secondary)
                }
                .contentShape(Rectangle())
            }
        }
        HStack {
            TextField("Новая подборка", text: $newName)
            Button("Добавить") {
                let name = trimmed
                guard !name.isEmpty else { return }
                let c = store.addCollection(name: name)
                selected.insert(c.id)
                newName = ""
            }
            .buttonStyle(.borderless)
            .disabled(trimmed.isEmpty)
        }
    }
}

// MARK: - Книги в подборку (мультивыбор)

struct BookPickForCollectionSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let collectionId: UUID

    @State private var selected: Set<UUID> = []
    @State private var loaded = false

    init(collectionId: UUID) {
        self.collectionId = collectionId
    }

    var body: some View {
        let books = store.books()
        NavigationStack {
            List {
                if books.isEmpty {
                    Text("Книг пока нет. Их можно добавить на вкладке «Книги».")
                        .foregroundStyle(.secondary)
                }
                ForEach(books) { b in
                    Button {
                        if selected.contains(b.id) {
                            selected.remove(b.id)
                        } else {
                            selected.insert(b.id)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            BookCoverView(title: b.title, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.title)
                                    .foregroundStyle(.primary)
                                if !b.author.isEmpty {
                                    Text(b.author)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: selected.contains(b.id) ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(selected.contains(b.id) ? Palette.accent : Color.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                }
            }
            .navigationTitle("Книги в подборке")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { save() }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let col = store.data.collections.first(where: { $0.id == collectionId }) {
                    selected = Set(col.bookIds)
                }
            }
        }
    }

    private func save() {
        guard let col = store.data.collections.first(where: { $0.id == collectionId }) else {
            dismiss()
            return
        }
        let current = Set(col.bookIds)
        for b in store.data.books {
            let want = selected.contains(b.id)
            if want && !current.contains(b.id) {
                store.addBook(b.id, toCollection: collectionId)
            } else if !want && current.contains(b.id) {
                store.removeBook(b.id, fromCollection: collectionId)
            }
        }
        dismiss()
    }
}

// MARK: - Чтение вручную

struct BookManualSessionSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let bookId: UUID

    @State private var day: Date
    @State private var startTime: Date
    @State private var endTime: Date

    init(bookId: UUID) {
        self.bookId = bookId
        let end = Date().roundedTo5
        let start = end.adding(minutes: -30)
        _day = State(initialValue: start)
        _startTime = State(initialValue: start)
        _endTime = State(initialValue: end)
    }

    /// Начало и конец; если конец раньше начала — чтение через полночь.
    private var resolved: (start: Date, end: Date) {
        let s = day.withTime(of: startTime)
        var e = day.withTime(of: endTime)
        if e < s { e = e.adding(days: 1) }
        return (s, e)
    }

    private var minutes: Int {
        let r = resolved
        return max(0, Int(r.end.timeIntervalSince(r.start) / 60))
    }

    private var footerText: String {
        minutes > 0 ? "Получится: " + Fmt.minutes(minutes) : "Конец должен отличаться от начала."
    }

    var body: some View {
        NavigationStack {
            Form {
                if let book = store.book(bookId) {
                    Section {
                        Text(book.title).font(.headline)
                    }
                }
                Section {
                    DatePicker("День", selection: $day, in: ...Date(), displayedComponents: .date)
                    DatePicker("Начало", selection: $startTime, displayedComponents: .hourAndMinute)
                    DatePicker("Конец", selection: $endTime, displayedComponents: .hourAndMinute)
                } footer: {
                    Text(footerText)
                }
            }
            .navigationTitle("Чтение вручную")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить") { save() }
                        .disabled(minutes <= 0)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let r = resolved
        guard r.end > r.start, store.book(bookId) != nil else { return }
        store.addSession(bookId: bookId, start: r.start, end: r.end)
        dismiss()
    }
}

// MARK: - Заметка или цитата

struct BookNoteSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let bookId: UUID

    @State private var text = ""
    @State private var isQuote = false
    @FocusState private var focused: Bool

    init(bookId: UUID) {
        self.bookId = bookId
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var placeholder: String { isQuote ? "Цитата" : "Мысль, впечатление…" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(3...12)
                        .focused($focused)
                        .italic(isQuote)
                    Toggle("Это цитата", isOn: $isQuote)
                }
            }
            .navigationTitle("Заметка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        guard !trimmed.isEmpty, store.book(bookId) != nil else { return }
                        store.addNote(bookId: bookId, text: trimmed, isQuote: isQuote)
                        dismiss()
                    }
                    .disabled(trimmed.isEmpty)
                }
            }
            .onAppear { focused = true }
        }
    }
}

// MARK: - Хранилище: подборки книги

extension AppStore {
    /// Привести подборки книги к выбранному набору: добавить в отмеченные, убрать из остальных.
    func syncBookCollections(bookId: UUID, selected: Set<UUID>) {
        for c in data.collections {
            let has = c.bookIds.contains(bookId)
            let want = selected.contains(c.id)
            if want && !has {
                addBook(bookId, toCollection: c.id)
            } else if !want && has {
                removeBook(bookId, fromCollection: c.id)
            }
        }
    }
}
