import SwiftUI

enum MinesweeperModule: GameModule {
    static let definition = GameDefinition(
        id: "minesweeper",
        title: "Buscaminas",
        tagline: "Despeja el campo sin pisar minas",
        symbol: "flag.fill",
        colors: [Color(hex: 0x5E6BFF), Color(hex: 0xFF5D73)],
        mode: .solo,
        category: .puzzle,
        supportsBots: false,
        rules: "Toca una casilla para destaparla; el número dice cuántas minas la rodean. Mantén presionado (o usa el modo bandera) para marcar una mina. Toca un número con todas sus banderas para destapar alrededor. El primer toque nunca es mina. Gana despejando todo lo que no es mina: más rápido, más puntos.",
        makeView: { session in AnyView(MinesweeperView(session: session)) }
    )
}
