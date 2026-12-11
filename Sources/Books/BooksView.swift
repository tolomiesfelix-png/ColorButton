import SwiftUI

/// Навигация внутри вкладки «Книги».
enum BookRoute: Hashable {
    case book(UUID)
    case collection(UUID)
}

enum BookFilter: String, CaseIterable, Identifiable, Hashable {
    case all, want, reading, read, dropped

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "Все"
        case .want: return BookStatus.want.shortTitle
        case .reading: return BookStatus.reading.shortTitle
        case .read: return BookStatus.read.shortTitle
        case .dropped: return BookStatus.dropped.shortTitle
        }
    }

    var status: BookStatus? {
        switch self {
        case .all: return nil
        case .want: return .want
        case .reading: return .reading
        case .read: return .read
        case .dropped: return .dropped
        }
    }
}

/// Вкладка «Книги»: читаю сейчас, подборки, список с фильтром.
struct BooksView: View {
    @Environment(AppStore.self) private var store
    @State private var path: [BookRoute] = []
    @State private var filter: BookFilter = .all
    @State private var showNewBook = false
    @State private var showNewCollection = false
    @State private var newCollectionName = ""

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Книги")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showNewBook = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Новая книга")
                    }
                }
                .navigationDestination(for: BookRoute.self) { route in
                    switch route {
                    case .book(let id):
                        BookDetailView(bookId: id)
                    case .collection(let id):
                        CollectionDetailView(collectionId: id)
                    }
                }
                .sheet(isPresented: $showNewBook) {
                    NewBookSheet()
                }
                .alert("Новая подборка", isPresented: $showNewCollection) {
                    TextField("Название", text: $newCollectionName)
                    Button("Создать") { createCollection() }
                    Button("Отмена", role: .cancel) {}
                } message: {
                    Text("Например: «Развитие речи», «Понимание людей».")
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.data.books.isEmpty && store.data.collections.isEmpty {
            ContentUnavailableView {
                Label("Книг пока нет", systemImage: "book")
            } description: {
                Text("Добавьте книгу кнопкой «+» или загрузите список, который подготовит Claude, через «Ещё → Импорт».")
            } actions: {
                Button("Добавить книгу") { showNewBook = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            booksList
        }
    }

    private var booksList: some View {
        let reading = store.readingBooks
        let filtered = store.books(status: filter.status)
        return List {
            if !reading.isEmpty {
                Section {
                    ForEach(reading) { book in
                        BookReadingCard(book: book) {
                            path.append(.book(book.id))
                        }
                    }
                } header: {
                    Text("Читаю сейчас")
                }
            }

            Section {
                collectionsStrip
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } header: {
                Text("Подборки")
            }

            Section {
                Picker("Фильтр", selection: $filter) {
                    ForEach(BookFilter.allCases) { f in
                        Text(f.title).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                if filtered.isEmpty {
                    Text(filter == .all ? "Книг пока нет." : "Нет книг с этим статусом.")
                        .foregroundStyle(.secondary)
                }
                ForEach(filtered) { book in
                    NavigationLink(value: BookRoute.book(book.id)) {
                        BookRow(book: book, showStatus: filter == .all)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var collectionsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(store.collections) { c in
                    Button {
                        path.append(.collection(c.id))
                    } label: {
                        BookCollectionCard(name: c.name, count: store.books(in: c.id).count)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    newCollectionName = ""
                    showNewCollection = true
                } label: {
                    BookAddCollectionCard()
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
        }
    }

    private func createCollection() {
        let name = newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        store.addCollection(name: name)
        newCollectionName = ""
    }
}

// MARK: - Карточки

/// Карточка «Читаю сейчас».
struct BookReadingCard: View {
    @Environment(AppStore.self) private var store
    private let book: Book
    private let onOpen: () -> Void

    init(book: Book, onOpen: @escaping () -> Void) {
        self.book = book
        self.onOpen = onOpen
    }

    var body: some View {
        let stats = store.stats(bookId: book.id)
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onOpen) {
                HStack(alignment: .top, spacing: 14) {
                    BookCoverView(title: book.title, size: 70)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(book.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        if !book.author.isEmpty {
                            Text(book.author)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Label(Fmt.days(stats.readingDays) + " · " + Fmt.minutes(stats.minutes),
                              systemImage: "clock")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            BookReadButton(book: book, title: "Начать чтение")
        }
        .padding(.vertical, 6)
    }
}

/// Кнопка «▶ Читать» — запускает общий таймер. Если таймер уже идёт — не перезаписывает его.
struct BookReadButton: View {
    @Environment(AppStore.self) private var store
    private let book: Book
    private let title: String

    init(book: Book, title: String) {
        self.book = book
        self.title = title
    }

    var body: some View {
        if let t = store.timer, t.refKind == .book, t.refId == book.id {
            Label("Идёт чтение", systemImage: "timer")
                .font(.headline)
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Palette.accent.opacity(0.12))
                )
        } else {
            VStack(spacing: 4) {
                Button {
                    store.startTimer(refKind: .book, refId: book.id, title: book.title)
                } label: {
                    Label(title, systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(store.timer != nil)
                if store.timer != nil {
                    Text("Сейчас идёт другой таймер")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Карточка подборки в горизонтальной ленте.
struct BookCollectionCard: View {
    private let name: String
    private let count: Int

    init(name: String, count: Int) {
        self.name = name
        self.count = count
    }

    var body: some View {
        let color = BookCoverView.color(for: name)
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "books.vertical.fill")
                .font(.title3)
                .foregroundStyle(color)
            Spacer(minLength: 0)
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(Fmt.plural(count, "\(count) книга", "\(count) книги", "\(count) книг"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(width: 140, height: 112, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color.opacity(0.14))
        )
        .contentShape(Rectangle())
    }
}

/// Последняя карточка ленты: «+ Подборка».
struct BookAddCollectionCard: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
            Text("Подборка")
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(Palette.accent)
        .frame(width: 112, height: 112)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Palette.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
        .contentShape(Rectangle())
    }
}

/// Строка книги в списке.
struct BookRow: View {
    private let book: Book
    private let showStatus: Bool

    init(book: Book, showStatus: Bool = false) {
        self.book = book
        self.showStatus = showStatus
    }

    var body: some View {
        HStack(spacing: 12) {
            BookCoverView(title: book.title, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .lineLimit(2)
                if !book.author.isEmpty {
                    Text(book.author)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if showStatus {
                Text(book.status.shortTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
