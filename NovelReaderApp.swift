
import SwiftUI
import SwiftData

@main
struct NovelReaderApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [SavedNovel.self, SavedChapter.self])
    }
}

struct RootView: View {
    @AppStorage("novelReaderDarkMode") private var darkMode = false

    var body: some View {
        TabView {
            LibraryView()
                .tabItem {
                    Label("Library", systemImage: "books.vertical")
                }

            ReaderView()
                .tabItem {
                    Label("Reader", systemImage: "book")
                }

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
        }
        .preferredColorScheme(darkMode ? .dark : .light)
    }
}
