import SwiftUI

enum PongModule: GameModule {
    static let definition = GameDefinition(
        id: "pong",
        title: "Ping Pong",
        tagline: "Cara a cara, cada uno en su extremo",
        symbol: "figure.table.tennis",
        colors: [Color(hex: 0x00C2A8), Color(hex: 0x0A5D8F)],
        mode: .duel,
        category: .arcade,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Pongan el teléfono en la mesa, cada jugador en un extremo. Mueve tu paleta deslizando el dedo en tu mitad de la pantalla; pueden tocar los dos a la vez. Si la pelota pasa tu paleta, punto para el rival. Gana el primero en llegar a \(PongEngine.winningScore). Donde pegue la pelota en la paleta cambia el ángulo.",
        makeView: { session in AnyView(PongView(session: session)) },
        closeButton: .midline
    )
}
