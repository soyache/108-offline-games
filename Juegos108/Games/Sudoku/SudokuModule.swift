import SwiftUI

enum SudokuModule: GameModule {
    static let definition = GameDefinition(
        id: "sudoku",
        title: "Sudoku",
        tagline: "Del 1 al 9 sin repetir",
        symbol: "square.grid.3x3.fill",
        colors: [Color(hex: 0x52C7FF), Color(hex: 0x3B3FCF)],
        mode: .solo,
        category: .puzzle,
        supportsBots: false,
        rules: "Llena el tablero para que cada fila, columna y caja de 3×3 tenga los números del 1 al 9 sin repetir. Toca una casilla y luego un número. Usa Notas para apuntar candidatos. Con 3 errores pierdes. Más rápido y con menos errores, más puntos.",
        makeView: { session in AnyView(SudokuView(session: session)) }
    )
}
