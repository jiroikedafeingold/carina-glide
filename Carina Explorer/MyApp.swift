import SwiftUI

@main struct MyApp: App {
    @State private var settings = AppSettings()
    @State private var bookmarks = BookmarkStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(settings)
                .environment(bookmarks)
        }
    }
}
