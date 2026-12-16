import SwiftUI

enum RPSModule: GameModule {
    static let definition = GameDefinition(
        id: "piedrapapeltijera",
        title: "Piedra, papel o tijera",
        tagline: "Elijan en secreto y… ¡ya!",
        symbol: "hand.raised.fingers.spread.fill",
        colors: [Color(hex: 0xFF8A3D), Color(hex: 0xD6336C)],
        mode: .duel,
        category: .classic,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Pongan el teléfono en la mesa, cada uno en un extremo. Cada jugador elige su mano en su lado sin que el otro vea; cuando los dos eligieron se revelan. Piedra gana a tijera, tijera gana a papel y papel gana a piedra. Gana el primero en llevarse \(RPSMatch.defaultTarget) rondas.",
        makeView: { session in AnyView(RPSView(session: session)) }
    )
}
