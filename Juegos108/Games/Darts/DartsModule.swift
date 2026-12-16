import SwiftUI

enum DartsModule: GameModule {
    static let definition = GameDefinition(
        id: "darts301",
        title: "Dardos 301",
        tagline: "Llega exacto a cero antes que tu rival",
        symbol: "target",
        colors: [Color(hex: 0xE23B3B), Color(hex: 0x1E8F4E)],
        mode: .duel,
        category: .sports,
        seating: .turns,
        supportsBots: true,
        rules: "Cada jugador empieza con \(DartsGame.startScore) puntos y lanza 3 dardos por turno. Se apunta con dos barras que no paran: el primer toque fija la altura y el segundo fija el lado y lanza el dardo. Los puntos se restan; el anillo exterior vale doble y el interior triple. Gana quien llegue exactamente a 0. Si te pasas, el turno no cuenta. Tras \(DartsGame.maxRounds) rondas gana quien tenga menos puntos.",
        makeView: { session in AnyView(DartsView(session: session)) }
    )
}
