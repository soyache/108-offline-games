import SwiftUI

enum DefensaModule: GameModule {
    static let definition = GameDefinition(
        id: "defensa",
        title: "Defensa Estelar",
        tagline: "Detén las oleadas de naves enemigas",
        symbol: "location.north.fill",
        colors: [Color(hex: 0x4D8BFF), Color(hex: 0x1C0B3A)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Una formación de naves baja poco a poco. Mueve tu nave deslizando el dedo sobre la cancha (dispara mientras tocas) o con la palanca y el botón A (empujar la palanca hacia arriba también dispara). Escóndete detrás de los escudos verdes, que se van rompiendo. Las de arriba valen más y el platillo rosa da puntos extra. Si la formación llega a la línea roja o te quedas sin naves, se acaba. Cada oleada es más rápida.",
        makeView: { session in AnyView(DefensaView(session: session)) }
    )
}

struct DefensaView: View {
    let session: GameSession
    @State private var engine: DefensaEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: DefensaEngine(shipColor: session.players.first?.color ?? Arcade.cyan))
    }

    var body: some View {
        // Naves: palanca y botón. Con diagonales se puede disparar (arriba) sin dejar de moverse.
        SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.blue, mandos: ConsolaMandos(
            tipo: .palanca,
            color: Arcade.cyan,
            diagonales: true,
            botones: [ConsolaBoton(boton: .action, letra: "A", texto: "Disparar", color: Arcade.magenta)]
        ))
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: DefensaModule.definition, players: players, store: store))
        .environment(store)
}
