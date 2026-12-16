import SwiftUI

enum AirHockeyModule: GameModule {
    static let definition = GameDefinition(
        id: "airhockey",
        title: "Air Hockey",
        tagline: "Disco, paletas y reflejos",
        symbol: "hockey.puck",
        colors: [Color(hex: 0x38D6FF), Color(hex: 0x3A3FD9)],
        mode: .duel,
        category: .arcade,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Pongan el teléfono en la mesa, cada jugador en un extremo. Mueve tu paleta con el dedo en tu mitad (no puedes cruzar la línea roja) y golpea el disco hacia el arco rival. Pueden jugar los dos a la vez. Gana el primero en meter \(AirHockeyEngine.winningScore) goles.",
        makeView: { session in AnyView(AirHockeyView(session: session)) },
        closeButton: .midline
    )
}
