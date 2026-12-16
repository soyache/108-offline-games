import Foundation

/// Lista de todos los juegos de la app.
///
/// Para agregar un juego: crea `Games/<Nombre>/` con un `<Nombre>Module: GameModule`
/// y añade UNA línea aquí, en orden alfabético dentro de su sección.
/// (El orden alfabético evita conflictos de git cuando varias ramas agregan juegos a la vez.)
enum GameRegistry {
    static let all: [GameDefinition] = duels + solo

    // MARK: Duelos (orden alfabético)
    static let duels: [GameDefinition] = [
        DartsModule.definition,
        PongModule.definition,
        TicTacToeModule.definition,
    ]

    // MARK: Un jugador (orden alfabético)
    static let solo: [GameDefinition] = [
        KlondikeModule.definition,
        Merge2048Module.definition,
        MemoryMatchModule.definition,
        MinesweeperModule.definition,
        SudokuModule.definition,
    ]

    static func definition(id: String) -> GameDefinition? {
        all.first { $0.id == id }
    }
}
