import SwiftUI

/// Подборка: её книги, добавление и удаление из подборки, переименование.
struct CollectionDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let collectionId: UUID

    @State private var showPicker = false
    @State private var showNewBook = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var confirmDelete = false

    init(collectionId: UUID) {
        self.collectionId = collectionId
    }

    var body: some View {
        if let col = store.data.collections.first(where: { $0.id == collectionId }) {
            content(col)
        } else {
            ContentUnavailableView("Подборка удалена", systemImage: "trash",
                                   description: Text("Этой подборки больше нет. Книги остались в разделе «Книги»."))
        }
    }

    private func content(_ col: BookCollection) -> some View {
        let books = store.books(in: col.id)
        return List {
            Section {
                if books.isEmpty {
                    Text("В подборке пока нет книг.")
                        .foregroundStyle(.secondary)
                }
                ForEach(books) { b in
                    NavigationLink(value: BookRoute.book(b.id)) {
                        BookRow(book: b, showStatus: true)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.removeBook(b.id, fromCollection: col.id)
                        } label: {
                            Label("Убрать из подборки", systemImage: "minus.circle")
                        }
                    }
                }
            } footer: {
                if !books.isEmpty {
                    Text(Fmt.plural(books.count, "\(books.count) книга", "\(books.count) книги", "\(books.count) книг")
                         + " · смахните влево, чтобы убрать из подборки")
                }
            }
            Section {
                Button {
                    showPicker = true
                } label: {
                    Label("Добавить книги", systemImage: "plus")
                }
                Button {
                    showNewBook = true
                } label: {
                    Label("Новая книга в подборку", systemImage: "square.and.pencil")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(col.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        renameText = col.name
                        showRename = true
                    } label: {
                        Label("Переименовать", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Удалить подборку", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Действия")
            }
        }
        .sheet(isPresented: $showPicker) {
            BookPickForCollectionSheet(collectionId: col.id)
        }
        .sheet(isPresented: $showNewBook) {
            NewBookSheet(presetCollectionId: col.id)
        }
        .alert("Переименовать подборку", isPresented: $showRename) {
            TextField("Название", text: $renameText)
            Button("Сохранить") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { store.renameCollection(col.id, to: name) }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Удалить подборку?", isPresented: $confirmDelete) {
            Button("Удалить", role: .destructive) {
                dismiss()
                store.deleteCollection(col.id)
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Книги не удалятся — пропадёт только подборка.")
        }
    }
}
