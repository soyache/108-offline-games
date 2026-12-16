import SwiftUI

enum DotsAndBoxesModule: GameModule {
    static let definition = GameDefinition(
        id: "dotsandboxes",
        title: "Puntos y cajas",
        tagline: "Cierra cuadros y repite turno",
        symbol: "square.grid.3x3",
        colors: [Color(hex: 0xFF8A3D), Color(hex: 0xC2410C)],
        mode: .duel,
        category: .board,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Por turnos, cada jugador traza una línea entre dos puntos vecinos. Si con tu línea cierras uno o más cuadros, son tuyos y vuelves a jugar. Cuando ya no quedan líneas, gana quien tenga más cuadros. Cuidado con dejar el tercer lado de un cuadro: se lo regalas al rival.",
        makeView: { session in AnyView(DotsAndBoxesView(session: session)) }
    )
}
