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
        rules: "Caen piezas de cuatro cuadros. Muévelas con las flechas o deslizando el dedo, y gíralas tocando la cancha o con el botón de girar. Completa una fila entera para borrarla: varias líneas de una vez dan muchos más puntos. Desliza hacia abajo para dejarla caer de golpe y hacia arriba para guardarla. Cada 10 líneas sube el nivel y caen más rápido.",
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
        SoloArcadeScreen(session: session, engine: engine, frameColors: [Color(hex: 0x2A1660), Color(hex: 0x0E2A5A)]) { total in
            let size = total.soloArcadeDeckHalf
            SoloArcadeControlDeck(size: total) {
                SoloArcadeDPad(
                    engine: engine,
                    size: size.soloArcadeKeySize(fraction: 0.95, min: 110, max: 190),
                    tint: Color(hex: 0x4D8BFF),
                    upSymbol: "arrow.down.to.line",
                    upName: "Dejar caer",
                    downName: "Bajar rápido"
                )
            } right: {
                HStack(spacing: 14) {
                    SoloArcadeKey(
                        symbol: "square.on.square",
                        caption: "Guardar",
                        diameter: size.soloArcadeKeySize(fraction: 0.38, min: 44, max: 62),
                        tint: Color(hex: 0x3DDC84),
                        accessibilityName: "Guardar pieza",
                        onPress: { engine.press(.special) }
                    )
                    SoloArcadeKey(
                        symbol: "arrow.clockwise",
                        caption: "Girar",
                        diameter: size.soloArcadeKeySize(fraction: 0.55, min: 56, max: 88),
                        tint: Color(hex: 0xB65CFF),
                        accessibilityName: "Girar",
                        onPress: { engine.press(.action) }
                    )
                }
            }
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: BloquesModule.definition, players: players, store: store))
        .environment(store)
}
