import SwiftUI

enum BookDetailTab: String, CaseIterable, Identifiable, Hashable {
    case sessions, notes
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sessions: return "Чтение"
        case .notes: return "Заметки"
        }
    }
}

/// Листы карточки книги.
enum BookDetailSheet: String, Identifiable {
    case edit, plan, manual, note, collections
    var id: String { rawValue }
}

/// Карточка книги: статус, подборки, статистика, чтения и заметки.
struct BookDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let bookId: UUID

    @State private var tab: BookDetailTab = .sessions
    @State private var sheet: BookDetailSheet? = nil
    @State private var confirmDelete = false

    init(bookId: UUID) {
        self.bookId = bookId
    }

    var body: some View {
        if let book = store.book(bookId) {
            content(book)
        } else {
            ContentUnavailableView("Книга удалена", systemImage: "trash",
                                   description: Text("Этой книги больше нет."))
        }
    }

    private func content(_ book: Book) -> some View {
        let stats = store.stats(bookId: book.id)
        return List {
            headerSection(book)
            Section {
                HStack(spacing: 10) {
                    DealStatTile(title: "Дней чтения", value: "\(stats.readingDays)")
                    DealStatTile(title: "Всего", value: Fmt.minutes(stats.minutes))
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                HStack(spacing: 10) {
                    BookReadButton(book: book, title: "Читать")
                    Button {
                        sheet = .plan
                    } label: {
                        Label("В план", systemImage: "calendar.badge.plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                Picker("Раздел", selection: $tab) {
                    ForEach(BookDetailTab.allCases) { t in
                        Text(t.title).tag(t)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            if tab == .sessions {
                sessionsSection(book)
            } else {
                notesSection(book)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        sheet = .edit
                    } label: {
                        Label("Изменить", systemImage: "pencil")
                    }
                    Button {
                        sheet = .collections
                    } label: {
                        Label("Подборки", systemImage: "books.vertical")
                    }
                    Divider()
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Удалить книгу", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Действия")
            }
        }
        .sheet(item: $sheet) { s in
            sheetView(s, book: book)
        }
        .alert("Удалить книгу?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) {
                dismiss()
                store.deleteBook(book.id)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Удалятся и история чтения, и заметки. Отменить нельзя.")
        }
    }

    // MARK: Шапка

    @ViewBuilder
    private func headerSection(_ book: Book) -> some View {
        Section {
            HStack(alignment: .top, spacing: 16) {
                BookCoverView(title: book.title, size: 96)
                VStack(alignment: .leading, spacing: 6) {
                    Text(book.title)
                        .font(.title3.weight(.bold))
                    if !book.author.isEmpty {
                        Text(book.author)
                            .italic()
                            .foregroundStyle(.secondary)
                    }
                    statusMenu(book)
                        .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)

            collectionsRow(book)
        }
    }

    private func statusMenu(_ book: Book) -> some View {
        Menu {
            ForEach(BookStatus.allCases) { s in
                Button {
                    store.setStatus(s, bookId: book.id)
                } label: {
                    if s == book.status {
                        Label(s.title, systemImage: "checkmark")
                    } else {
                        Text(s.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(book.status.title)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Palette.accent.opacity(0.14)))
            .foregroundStyle(Palette.accent)
        }
        .buttonStyle(.borderless)
    }

    private func collectionsRow(_ book: Book) -> some View {
        let cols = store.collectionsContaining(book.id)
        return VStack(alignment: .leading, spacing: 8) {
            if cols.isEmpty {
                Text("Не входит в подборки")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                DealFlowLayout(spacing: 6) {
                    ForEach(cols) { c in
                        DealChip(text: c.name, color: BookCoverView.color(for: c.name))
                    }
                }
            }
            Button("Изменить подборки") {
                sheet = .collections
            }
            .font(.subheadline)
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    // MARK: Чтения

    @ViewBuilder
    private func sessionsSection(_ book: Book) -> some View {
        let sessions = store.sessions(bookId: book.id)
        Section {
            Button {
                sheet = .manual
            } label: {
                Label("Чтение вручную", systemImage: "plus")
            }
            if sessions.isEmpty {
                Text("Чтений пока нет. Нажмите «Читать» — время запишется само.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(sessions) { s in
                BookSessionRow(session: s)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.deleteSession(s.id)
                        } label: {
                            Label("Удалить", systemImage: "trash")
                        }
                    }
            }
        } header: {
            Text("История чтения")
        }
    }

    // MARK: Заметки

    @ViewBuilder
    private func notesSection(_ book: Book) -> some View {
        let notes = store.notes(bookId: book.id)
        Section {
            Button {
                sheet = .note
            } label: {
                Label("Заметка или цитата", systemImage: "plus")
            }
            if notes.isEmpty {
                Text("Здесь можно записывать мысли и понравившиеся цитаты.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(notes) { n in
                BookNoteRow(note: n)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.deleteNote(n.id)
                        } label: {
                            Label("Удалить", systemImage: "trash")
                        }
                    }
            }
        } header: {
            Text("Заметки")
        }
    }

    @ViewBuilder
    private func sheetView(_ s: BookDetailSheet, book: Book) -> some View {
        switch s {
        case .edit:
            NewBookSheet(editingId: book.id)
        case .plan:
            DealBookPlanSheet(refKind: .book, refId: book.id, title: book.title)
        case .manual:
            BookManualSessionSheet(bookId: book.id)
        case .note:
            BookNoteSheet(bookId: book.id)
        case .collections:
            BookCollectionsSheet(bookId: book.id)
        }
    }
}

/// Строка чтения: дата, время, минуты.
struct BookSessionRow: View {
    private let session: ReadingSession

    init(session: ReadingSession) {
        self.session = session
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.dayMonth(session.start))
                Text(Fmt.range(session.start, session.end))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.minutes(session.minutes))
                .font(.subheadline.weight(.medium))
        }
    }
}

/// Строка заметки; цитата — курсивом с цветной полосой слева.
struct BookNoteRow: View {
    private let note: BookNote

    init(note: BookNote) {
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if note.isQuote {
                Text(note.text)
                    .italic()
                    .padding(.leading, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Palette.accent)
                            .frame(width: 3)
                    }
            } else {
                Text(note.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(Fmt.dayMonth(note.date))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}
