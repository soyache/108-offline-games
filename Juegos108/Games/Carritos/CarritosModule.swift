import SwiftUI

enum CarritosModule: GameModule {
    static let definition = GameDefinition(
        id: "carritos",
        title: "Carritos",
        tagline: "Esquiva el tráfico a toda velocidad",
        symbol: "car.rear.fill",
        colors: [Color(hex: 0xFF5C8A), Color(hex: 0x3B1250)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Tu carrito va solo y cada vez más rápido. Cámbiate de carril con los botones o tocando la izquierda o la derecha de la carretera para esquivar los coches y camiones. Las monedas valen \(CarritosEngine.coinPoints) puntos y pasar rozando a un coche da \(CarritosEngine.nearMissPoints) extra. Un choque y se acaba.",
        makeView: { session in AnyView(CarritosView(session: session)) },
        sprite: [
            "................................",
            "................................",
            "................................",
            "................................",
            "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
            "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
            "MMMMMMMMMMMMMYYYYYYMMMMMMMMMMMMM",
            "MMMMMMMMMMMMYYYYYYYYMMMMMMMMMMMM",
            "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
            "RRRRRRRRRRYYYYYYYYYYYYRRRRRRRRRR",
            "RRRRRRRRRMMMMMMMMMMMMMMRRRRRRRRR",
            "RRRRRRRRRRYYYYYYYYYYYYRRRRRRRRRR",
            "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
            "..............WYYAW.............",
            ".............RAYYAR.............",
            "............RAAAAAACCC..........",
            "...........WAAAAAAARCR..........",
            "..........WAAAAAAAAAAW..........",
            ".........RAAAAAYYAAAAAR.........",
            "........RAAAAAAYYAAAAAR.........",
            "........WAAAAAAYYAAAAAAW........",
            ".......WAAPPPPPPPPPPPPAAW.......",
            "......RAAAPBBBBBBBBBBPAAAR......",
            ".....RAAAAPPPPPPPPPPPPAAAAR.....",
            "....WAAAPPPPPPPPPPPPPPPPAAAW....",
            "....WAAAPRRPPPPPPPPPPRRPAAAAW...",
            "...RAAAAPPPPPPPPPPPPPPPPAAAAR...",
            "..RAAAAAPPPPPPWWWWPPPPPPAAAAAR..",
            ".WAAAAAAPPPPPPPPPPPPPPPPAAAAAAW.",
            "WAAAAAAAKKKAAAAAAAAAAKKKAAAAAAAW",
            "AAAAAAAAKKKAAAAYYAAAAKKKAAAAAAAA",
            "AAAAAAAAAAAAAAAYYAAAAAAAAAAAAAAA",
        ]
    )
}

struct CarritosView: View {
    let session: GameSession
    @State private var engine: CarritosEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: CarritosEngine(playerColor: session.players.first?.color ?? Color(hex: 0xFF4D5E)))
    }

    var body: some View {
        let tint = session.players.first?.color ?? Color(hex: 0xFF4D5E)
        SoloArcadeScreen(session: session, engine: engine, frameColor: Retro.magenta) { size in
            // Nunca más anchos que su mitad: con el Duo cerrado la columna es angosta.
            let key = min(size.soloArcadeKeySize(fraction: 0.62, min: 64, max: 120), max(44, size.width / 2 - 8))
            HStack(spacing: 0) {
                SoloArcadeKey(symbol: "chevron.left", caption: "Izquierda", diameter: key, tint: tint, accessibilityName: "Carril izquierdo") {
                    engine.press(.left)
                }
                .frame(maxWidth: .infinity)
                SoloArcadeKey(symbol: "chevron.right", caption: "Derecha", diameter: key, tint: tint, accessibilityName: "Carril derecho") {
                    engine.press(.right)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
