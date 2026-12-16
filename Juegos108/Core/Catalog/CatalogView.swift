import SwiftUI

/// Pantalla principal: todos los juegos en cuadros de píxeles.
struct CatalogView: View {
    @Binding var path: [String]
    @State private var activeSession: GameSession?
    @Environment(ProfileStore.self) private var store

    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 170), spacing: 10)]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    hero
                    section("Elige un duelo", games: GameRegistry.duels)
                    if !GameRegistry.solo.isEmpty {
                        section("Un jugador", games: GameRegistry.solo)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .barraDeSecciones()
            .conBarraDuo()
            .navigationDestination(for: String.self) { gameID in
                if gameID == AjustesView.ruta {
                    AjustesView()
                } else if let definition = GameRegistry.definition(id: gameID) {
                    MatchSetupView(definition: definition) { session in
                        activeSession = session
                    }
                }
            }
        }
        .pantallaDeJuego(item: $activeSession) { session in
            GameHostView(session: session).environment(store)
        }
        #if DEBUG
        .onAppear {
            if activeSession == nil, path.isEmpty { activeSession = DebugLaunch.session(store: store) }
        }
        #endif
    }

    private var hero: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { heroTitle(size: 50) }
            HStack(spacing: 12) { heroTitle(size: 40) }
            HStack(spacing: 10) { heroTitle(size: 33) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("108 Juegos")
        .accessibilityAddTraits(.isHeader)
        .padding(.horizontal, 54)
        .frame(maxWidth: .infinity, minHeight: 44)
        .overlay(alignment: .trailing) { BotonSonido() }
        .overlay(alignment: .leading) {
            ArcadeIconButton(symbol: "gearshape.fill", name: "Ajustes", color: Arcade.cyan) { path.append(AjustesView.ruta) }
        }
        .padding(.top, 14)
    }

    @ViewBuilder private func heroTitle(size: CGFloat) -> some View {
        ArcadeTitle("108", size: size).fixedSize()
        Text("Juegos").font(Arcade.font(size)).foregroundStyle(Arcade.cyan).fixedSize()
    }

    private func section(_ title: String, games: [GameDefinition]) -> some View {
        VStack(spacing: 14) {
            Text(title)
                .font(Arcade.font(20))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(games) { game in
                    Button {
                        Haptics.tap()
                        Sonido.play(.toque)
                        path.append(game.id)
                    } label: {
                        GameCard(definition: game)
                    }
                    .buttonStyle(GameTileStyle())
                    .accessibilityLabel("\(game.title). \(game.tagline)")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Cuadro de un juego en el catálogo.
struct GameCard: View {
    let definition: GameDefinition

    var body: some View {
        VStack(spacing: 8) {
            GameIcon(definition: definition)
                .frame(maxWidth: 96)
                .frame(maxWidth: .infinity)
            Text(definition.title)
                .font(Arcade.font(13.3))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}

/// Marco azul que pasa a amarillo y rojo al tocar, como la casilla elegida en una máquina.
struct GameTileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .arcadeFrame(configuration.isPressed ? Arcade.yellow : Arcade.blue, lineWidth: 4)
            .overlay {
                if configuration.isPressed {
                    Rectangle().inset(by: -4).strokeBorder(Arcade.red, lineWidth: 4)
                }
            }
            .contentShape(Rectangle())
    }
}

/// Para filas y cuadros que se tocan: parpadean en vez de encogerse.
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed {
                    Rectangle().strokeBorder(Arcade.yellow, lineWidth: 4)
                }
            }
            .contentShape(Rectangle())
    }
}

#Preview {
    @Previewable @State var path: [String] = []
    CatalogView(path: $path)
        .environment(ProfileStore.preview())
        .preferredColorScheme(.dark)
}
