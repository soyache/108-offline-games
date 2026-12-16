import SwiftUI

extension EnvironmentValues {
    /// Sección abierta, para que cada pantalla principal ponga los tres botones en la barra lateral del Duo.
    @Entry var seccionAbierta: Binding<RootView.Section>?
}

/// Las tres secciones de la app con su propia botonera: abajo en pantallas altas, a la derecha en anchas
/// y en la barra lateral del sistema con el iPhone Duo plegado.
struct RootView: View {
    var body: some View {
        SeccionesView().detectaBarraDuo()
    }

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
        var simbolo: String {
            switch self {
            case .games: "square.grid.2x2.fill"
            case .players: "person.fill"
            case .history: "trophy.fill"
            }
        }
    }
}

private struct BarraDeSecciones: ViewModifier {
    @Environment(\.seccionAbierta) private var seccion

    func body(content: Content) -> some View {
        content.barraDuo(RootView.Section.allCases.map { item in
            AccionBarra(
                titulo: item.accessibilityName, simbolo: item.simbolo, corto: item.rawValue,
                color: Arcade.cyan, encendido: seccion?.wrappedValue == item
            ) { seccion?.wrappedValue = item }
        }, lugar: .topBarLeading)
    }
}

extension View {
    /// Juegos, Perfil y Tabla en la barra lateral. Va en la primera pantalla de cada sección.
    func barraDeSecciones() -> some View { modifier(BarraDeSecciones()) }
}

private struct SeccionesView: View {
    typealias Section = RootView.Section
    @Environment(\.barraLateral) private var barraLateral

    @State private var section: Section = .games
    @State private var catalogPath: [String] = []
    @State private var profilePath: [UUID] = []

    private var showsNav: Bool {
        guard !barraLateral else { return false }
        return switch section {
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
                Group {
                    switch section {
                    case .games: CatalogView(path: $catalogPath)
                    case .players: ProfilesView(path: $profilePath)
                    case .history: HistoryView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if showsNav {
                    nav(wide: wide)
                }
            }
        }
        .environment(\.seccionAbierta, $section)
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
                    Sonido.play(.seleccion)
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
