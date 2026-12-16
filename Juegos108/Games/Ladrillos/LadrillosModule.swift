import SwiftUI

enum LadrillosModule: GameModule {
    static let definition = GameDefinition(
        id: "ladrillos",
        title: "Ladrillos",
        tagline: "Rebota la pelota y rompe el muro",
        symbol: "rectangle.grid.3x2.fill",
        colors: [Color(hex: 0xFF8A3D), Color(hex: 0xFF4D5E)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Mueve la paleta deslizando el dedo sobre la cancha o sobre el panel de abajo, y toca para lanzar la pelota. Rompe todos los ladrillos para pasar de nivel; los de borde blanco aguantan dos golpes. Donde pegue la pelota en la paleta cambia el ángulo. Atrapa las cápsulas: A = paleta ancha, L = cámara lenta, M = multibola, + = vida extra. Tienes \(LadrillosEngine.startLives) vidas.",
        makeView: { session in AnyView(LadrillosView(session: session)) }
    )
}

struct LadrillosView: View {
    let session: GameSession
    @State private var engine: LadrillosEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: LadrillosEngine(paddleColor: session.players.first?.color ?? Arcade.cyan))
    }

    var body: some View {
        SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.orange) { total in
            let size = total.soloArcadeDeckHalf
            SoloArcadeControlDeck(size: total) {
                SoloArcadeTrackpad(hint: "Desliza para mover la paleta", tint: Arcade.orange) { fraction in
                    engine.steer(by: fraction)
                } onTap: {
                    engine.launch()
                }
            } right: {
                SoloArcadeKey(
                    symbol: "arrow.up.circle",
                    caption: "Lanzar",
                    diameter: size.soloArcadeKeySize(fraction: 0.55, min: 56, max: 86),
                    tint: Arcade.red,
                    accessibilityName: "Lanzar la pelota",
                    onPress: { engine.launch() }
                )
            }
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: LadrillosModule.definition, players: players, store: store))
        .environment(store)
}
