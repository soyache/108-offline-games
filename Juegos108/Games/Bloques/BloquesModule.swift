import SwiftUI

enum BloquesModule: GameModule {
    static let definition = GameDefinition(
        id: "bloques",
        title: "Bloques",
        tagline: "Acomoda las piezas y limpia líneas",
        symbol: "square.grid.2x2.fill",
        colors: [Color(hex: 0x7A3DFF), Color(hex: 0x38D6FF)],
        mode: .solo,
        category: .puzzle,
        supportsBots: false,
        rules: "Caen piezas de cuatro cuadros. Muévelas con la cruceta o deslizando el dedo, y gíralas con A o tocando la cancha; B guarda la pieza. Completa una fila entera para borrarla: varias líneas de una vez dan muchos más puntos. Desliza hacia abajo para dejarla caer de golpe y hacia arriba para guardarla. Cada 10 líneas sube el nivel y caen más rápido.",
        makeView: { session in AnyView(BloquesView(session: session)) }
    )
}

struct BloquesView: View {
    let session: GameSession
    @State private var engine: BloquesEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: BloquesEngine())
    }

    var body: some View {
        SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.magenta, mandos: ConsolaMandos(
            colorCruceta: Arcade.cyan,
            nombreArriba: "Dejar caer", nombreAbajo: "Bajar rápido",
            botones: [
                ConsolaBoton(boton: .action, letra: "A", texto: "Girar", color: Arcade.magenta),
                ConsolaBoton(boton: .special, letra: "B", texto: "Guardar", color: Arcade.green),
            ]
        ))
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: BloquesModule.definition, players: players, store: store))
        .environment(store)
}
