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
        AirHockeyModule.definition,
        BattleshipModule.definition,
        BlackjackModule.definition,
        CheckersModule.definition,
        ConnectFourModule.definition,
        DartsModule.definition,
        DotsAndBoxesModule.definition,
        EscuadronModule.definition,
        LightCyclesModule.definition,
        PenaltiesModule.definition,
        PongModule.definition,
        RPSModule.definition,
        ReversiModule.definition,
        TanksModule.definition,
        TenisMesaModule.definition,
        TicTacToeModule.definition,
    ]

    // MARK: Un jugador (orden alfabético)
    static let solo: [GameDefinition] = [
        AleteoModule.definition,
        BloquesModule.definition,
        CarritosModule.definition,
        DefensaModule.definition,
        KlondikeModule.definition,
        LaberintoModule.definition,
        LadrillosModule.definition,
        MemoryMatchModule.definition,
        Merge2048Module.definition,
        MinesweeperModule.definition,
        RitmoCuboModule.definition,
        RompecuadrosModule.definition,
        SaltoPixelModule.definition,
        SerpienteModule.definition,
        SudokuModule.definition,
        TrioPixelModule.definition,
        ViborasModule.definition,
    ]

    static func definition(id: String) -> GameDefinition? {
        all.first { $0.id == id }
    }
}
