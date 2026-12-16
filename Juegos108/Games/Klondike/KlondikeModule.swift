import SwiftUI

enum KlondikeModule: GameModule {
    static let definition = GameDefinition(
        id: "klondike",
        title: "Solitario",
        tagline: "El clásico de cartas Klondike",
        symbol: "suit.spade.fill",
        colors: [Color(hex: 0x2DBE8C), Color(hex: 0x0E6B5C)],
        mode: .solo,
        category: .cards,
        supportsBots: false,
        rules: "Sube todas las cartas a las 4 fundaciones, del As al Rey y por palo. En las columnas se apilan cartas en orden descendente alternando rojo y negro; solo un Rey puede ir a una columna vacía. Arrastra las cartas o toca una para moverla sola a la mejor jugada; si no hay, queda elegida y tocas el destino. Toca el mazo para robar.",
        makeView: { session in AnyView(KlondikeView(session: session)) }
    )
}
