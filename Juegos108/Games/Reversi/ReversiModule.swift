import SwiftUI

enum ReversiModule: GameModule {
    static let definition = GameDefinition(
        id: "reversi",
        title: "Reversi",
        tagline: "Encierra y voltea fichas rivales",
        symbol: "circle.lefthalf.filled",
        colors: [Color(hex: 0x1F9D55), Color(hex: 0x0B4D2A)],
        mode: .duel,
        category: .board,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Pon una ficha de modo que encierres en línea recta (horizontal, vertical o diagonal) una o más fichas rivales entre la nueva y otra tuya: todas las encerradas se voltean a tu color. Si no puedes encerrar nada, pasas. Cuando nadie puede jugar, gana quien tenga más fichas. Las esquinas valen oro.",
        makeView: { session in AnyView(ReversiView(session: session)) }
    )
}
