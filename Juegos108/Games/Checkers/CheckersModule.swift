import SwiftUI

enum CheckersModule: GameModule {
    static let definition = GameDefinition(
        id: "checkers",
        title: "Damas",
        tagline: "Salta, captura y corona",
        symbol: "circle.circle.fill",
        colors: [Color(hex: 0xC0392B), Color(hex: 0x5D1A12)],
        mode: .duel,
        category: .board,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Las fichas avanzan en diagonal una casilla. Para capturar, salta sobre una ficha rival a una casilla libre; capturar es obligatorio y puedes encadenar saltos. Al llegar al otro extremo tu ficha se corona y puede moverse hacia atrás. Gana quien deje al rival sin fichas o sin movimientos. 40 jugadas seguidas sin capturar ni avanzar una ficha sencilla son empate.",
        makeView: { session in AnyView(CheckersView(session: session)) }
    )
}
