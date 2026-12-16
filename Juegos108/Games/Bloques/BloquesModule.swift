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
        SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.magenta) { total in
            let size = total.soloArcadeDeckHalf
            if total.width < 330 {
                // Columna angosta (Duo cerrado): cruceta a la izquierda y los dos botones apilados.
                HStack(spacing: 10) {
                    pad(min(max(total.width - 92, 134), total.height))
                    VStack(spacing: 10) {
                        rotateKey(72)
                        holdKey(50)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                SoloArcadeControlDeck(size: total) {
                    pad(size.soloArcadeKeySize(fraction: 0.95, min: 134, max: 210))
                } right: {
                    HStack(spacing: 14) {
                        holdKey(size.soloArcadeKeySize(fraction: 0.38, min: 44, max: 72))
                        rotateKey(size.soloArcadeKeySize(fraction: 0.55, min: 56, max: 100))
                    }
                }
            }
        }
    }

    private func pad(_ size: CGFloat) -> some View {
        SoloArcadeDPad(
            engine: engine, size: size, tint: Arcade.cyan,
            upSymbol: "arrow.down.to.line", upName: "Dejar caer", downName: "Bajar rápido"
        )
    }

    private func holdKey(_ diameter: CGFloat) -> some View {
        SoloArcadeKey(
            symbol: "square.on.square", caption: "Guardar", diameter: diameter, tint: Arcade.green,
            accessibilityName: "Guardar pieza", onPress: { engine.press(.special) }
        )
    }

    private func rotateKey(_ diameter: CGFloat) -> some View {
        SoloArcadeKey(
            symbol: "arrow.clockwise", caption: "Girar", diameter: diameter, tint: Arcade.magenta,
            accessibilityName: "Girar", onPress: { engine.press(.action) }
        )
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: BloquesModule.definition, players: players, store: store))
        .environment(store)
}
