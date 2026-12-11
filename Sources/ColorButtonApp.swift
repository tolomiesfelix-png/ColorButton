import SwiftUI

@main
struct PlannerApp: App {
    @State private var store = AppStore()
    @State private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .tint(Palette.accent)
                .onOpenURL { url in
                    // Файл .json, открытый через «Поделиться → приложение».
                    router.pendingImport = ImportRequest(url: url)
                }
        }
    }
}

/// Навигация между вкладками и глобальные листы.
@Observable
final class AppRouter {
    enum Tab: Hashable { case day, deals, study, books, more }
    var tab: Tab = .day
    /// Файл, который нужно показать в предпросмотре импорта.
    var pendingImport: ImportRequest? = nil
}

struct ImportRequest: Identifiable {
    let id = UUID()
    let url: URL
}

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            DayView()
                .safeAreaInset(edge: .bottom) { TimerBar() }
                .tabItem { Label("День", systemImage: "calendar") }
                .tag(AppRouter.Tab.day)
            DealsView()
                .safeAreaInset(edge: .bottom) { TimerBar() }
                .tabItem { Label("Дела", systemImage: "checklist") }
                .tag(AppRouter.Tab.deals)
            StudyView()
                .safeAreaInset(edge: .bottom) { TimerBar() }
                .tabItem { Label("Учёба", systemImage: "graduationcap") }
                .tag(AppRouter.Tab.study)
            BooksView()
                .safeAreaInset(edge: .bottom) { TimerBar() }
                .tabItem { Label("Книги", systemImage: "book") }
                .tag(AppRouter.Tab.books)
            MoreView()
                .safeAreaInset(edge: .bottom) { TimerBar() }
                .tabItem { Label("Ещё", systemImage: "ellipsis") }
                .tag(AppRouter.Tab.more)
        }
        .sheet(item: $router.pendingImport) { req in
            ImportSheet(url: req.url)
        }
        .alert("Внимание", isPresented: Binding(
            get: { store.loadWarning != nil },
            set: { if !$0 { store.loadWarning = nil } })
        ) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(store.loadWarning ?? "")
        }
    }
}

/// «Учёба» — раздел отложен, пока Славик не начнёт этим заниматься (ТЗ, 5а).
struct StudyView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Учёба", systemImage: "graduationcap")
            } description: {
                Text("Раздел появится, когда вы начнёте этим заниматься. Программу занятий можно будет получить от Claude через импорт.")
            }
            .navigationTitle("Учёба")
        }
    }
}
