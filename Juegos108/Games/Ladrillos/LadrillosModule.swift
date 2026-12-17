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
        rules: "Mueve la paleta deslizando el dedo sobre la cancha o sobre el área grande de los controles, y toca para lanzar la pelota. Rompe todos los ladrillos para pasar de nivel; los de borde blanco aguantan dos golpes. Donde pegue la pelota en la paleta cambia el ángulo. Atrapa las cápsulas: A = paleta ancha, L = cámara lenta, M = multibola, + = vida extra. Tienes \(LadrillosEngine.startLives) vidas.",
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
        // Solo va de lado: un área grande para deslizar la paleta y tocar para lanzar.
        SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.orange,
                         mandos: ConsolaMandos(tipo: .deslizar("Desliza para mover\nToca para lanzar"), color: Arcade.orange))
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: LadrillosModule.definition, players: players, store: store))
        .environment(store)
}
