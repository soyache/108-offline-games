import SwiftUI

/// Las tres secciones de la app con su propia botonera: abajo en pantallas altas, a la derecha en anchas.
struct RootView: View {
    enum Section: String, CaseIterable, Identifiable {
        case games = "Juegos", players = "Perfil", history = "Tabla"
        var id: String { rawValue }
        var accessibilityName: String {
            switch self {
            case .games: "Juegos"
            case .players: "Jugadores"
            case .history: "Historial"
            }
        }
    }

    @State private var section: Section = .games
    @State private var catalogPath: [String] = []
    @State private var profilePath: [UUID] = []

    private var showsNav: Bool {
        switch section {
        case .games: catalogPath.isEmpty
        case .players: profilePath.isEmpty
        case .history: true
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height * 1.1
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                TabView(selection: $section) {
                    Tab(value: Section.games) {
                        CatalogView(path: $catalogPath).toolbarVisibility(.hidden, for: .tabBar)
                    }
                    Tab(value: Section.players) {
                        ProfilesView(path: $profilePath).toolbarVisibility(.hidden, for: .tabBar)
                    }
                    Tab(value: Section.history) {
                        HistoryView().toolbarVisibility(.hidden, for: .tabBar)
                    }
                }
                if showsNav {
                    nav(wide: wide)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .scanlines()
        #if DEBUG
        .onAppear {
            if let id = DebugLaunch.setupID { catalogPath = [id] }
            if let name = DebugLaunch.section, let item = Section(rawValue: name) { section = item }
        }
        #endif
    }

    private func nav(wide: Bool) -> some View {
        let layout = wide ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(Section.allCases) { item in
                let isOn = item == section
                Button {
                    Haptics.selection()
                    section = item
                } label: {
                    Text(item.rawValue)
                        .font(Arcade.font(17))
                        .foregroundStyle(isOn ? .black : Arcade.cyan)
                        .frame(maxWidth: wide ? 104 : .infinity, minHeight: 48)
                        .arcadeFrame(Arcade.cyan, fill: isOn ? Arcade.cyan : .black)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.accessibilityName)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.horizontal, wide ? 14 : 16)
        .padding(.vertical, wide ? 16 : 8)
        .frame(maxHeight: wide ? .infinity : nil)
    }
}

#Preview {
    RootView()
        .environment(ProfileStore.preview())
        .preferredColorScheme(.dark)
}
