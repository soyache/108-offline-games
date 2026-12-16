import SwiftUI

enum TicTacToeModule: GameModule {
    static let definition = GameDefinition(
        id: "tictactoe",
        title: "Gato",
        tagline: "X y 0: tres en línea",
        symbol: "number",
        colors: [Color(hex: 0x4D8BFF), Color(hex: 0x7A3DFF)],
        mode: .duel,
        category: .board,
        seating: .turns,
        supportsBots: true,
        rules: "Por turnos, cada jugador pone su ficha (X o 0) en una casilla. Gana quien complete primero una línea de tres: horizontal, vertical o diagonal. Si se llena el tablero, es empate. En cada revancha empieza el otro jugador.",
        makeView: { session in AnyView(TicTacToeView(session: session)) }
    )
}
