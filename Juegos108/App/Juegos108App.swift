import SwiftUI

@main
struct Juegos108App: App {
    @State private var store = ProfileStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Juegos", systemImage: "gamecontroller.fill") {
                CatalogView()
            }
            Tab("Jugadores", systemImage: "person.2.fill") {
                ProfilesView()
            }
            Tab("Historial", systemImage: "clock.arrow.circlepath") {
                HistoryView()
            }
        }
    }
}

#Preview {
    RootView()
        .environment(ProfileStore.preview())
        .preferredColorScheme(.dark)
}
