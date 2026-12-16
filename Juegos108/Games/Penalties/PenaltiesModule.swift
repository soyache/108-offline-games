import SwiftUI

enum PenaltiesModule: GameModule {
    static let definition = GameDefinition(
        id: "penales",
        title: "Penales",
        tagline: "Tanda de 5 y muerte súbita",
        symbol: "soccerball",
        colors: [Color(hex: 0x2FBF71), Color(hex: 0x0B6E4F)],
        mode: .duel,
        category: .sports,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Pongan el teléfono en la mesa, cada uno en un extremo. En cada tiro uno patea y el otro ataja: el pateador elige a qué parte del arco tira y el portero a dónde se lanza, los dos en secreto en su lado. Arriba en las esquinas es más difícil de atajar, pero se puede ir afuera. \(PenaltyShootout.regulationKicks) tiros por jugador; si empatan, muerte súbita.",
        makeView: { session in AnyView(PenaltiesView(session: session)) }
    )
}
