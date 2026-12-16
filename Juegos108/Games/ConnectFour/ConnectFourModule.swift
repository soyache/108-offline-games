import SwiftUI

enum ConnectFourModule: GameModule {
    static let definition = GameDefinition(
        id: "connectfour",
        title: "Conecta 4",
        tagline: "Deja caer fichas y alinea cuatro",
        symbol: "circle.grid.3x3.fill",
        colors: [Color(hex: 0x2F6BFF), Color(hex: 0x1C3FA8)],
        mode: .duel,
        category: .board,
        seating: .turns,
        supportsBots: true,
        rules: "Por turnos, cada jugador deja caer una ficha en una de las 7 columnas; la ficha cae hasta el fondo. Gana quien alinee primero cuatro fichas suyas en horizontal, vertical o diagonal. Si se llena el tablero, es empate.",
        makeView: { session in AnyView(ConnectFourView(session: session)) }
    )
}
