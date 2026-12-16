import SwiftUI

@main
struct Juegos108App: App {
    @UIApplicationDelegateAdaptor(DelegadoApp.self) private var delegado
    #if DEBUG
    @State private var store = DebugLaunch.isDemo ? ProfileStore.preview() : ProfileStore()
    #else
    @State private var store = ProfileStore()
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { Sonido.preparar() }
        }
    }
}
