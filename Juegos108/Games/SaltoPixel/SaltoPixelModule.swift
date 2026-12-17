import SwiftUI

enum SaltoPixelModule: GameModule {
    static let definition = GameDefinition(
        id: "saltopixel",
        title: "Salto Pixel",
        tagline: "Carga el salto y cae en la plataforma",
        symbol: "figure.jumprope",
        colors: [Color(hex: 0x22E0FF), Color(hex: 0x0A1470)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Mantén presionado (en la pantalla o en el botón A) para cargar el salto y suelta para saltar: mientras más lo mantienes, más lejos llega. Cada plataforma vale 1 punto. Si caes justo en el centro sumas combo: 2, 4, 6… puntos seguidos. Las plataformas con estrella dan \(SaltoPixelEngine.bonusPoints) extra. Si te quedas corto o te pasas, te caes y se acaba.",
        makeView: { session in AnyView(SaltoPixelView(session: session)) },
        sprite: [
            "................................",
            "................................",
            "................................",
            "................................",
            "............WWWW................",
            "............WKKW................",
            "............WWWW....Y...........",
            "............WWWW..Y.............",
            "............PPPP................",
            "............PPPP...CCCCCCCCCCC..",
            "............PPPP...CCCCWWWCCCC..",
            "..........Y.PPPP...CCCCCCCCCCC..",
            "............PPPP...BBBBBBBBBBB..",
            "...........WW..WW..BBBBBBBBBBB..",
            ".........Y.WW..WW..BBBBBBBBBBB..",
            "...................BBBBBBBBBBB..",
            "...................BBBBBBBBBBB..",
            "........Y..........BBBBBBBBBBB..",
            "................................",
            "................................",
            "..MMMMMMMMMMMMM.................",
            "..MMMMMMMMMMMMM.................",
            "..MMMMMMMMMMMMM.................",
            "..RRRRRRRRRRRRR.................",
            "..RRRRRRRRRRRRR.................",
            "..RRRRRRRRRRRRR.................",
            "..RRRRRRRRRRRRR.................",
            "..RRRRRRRRRRRRR.................",
            "..RRRRRRRRRRRRR.................",
            "..RRRRRRRRRRRRR.................",
            "..RRRRRRRRRRRRR.................",
            "................................",
        ]
    )
}

struct SaltoPixelView: View {
    let session: GameSession
    @State private var engine: SaltoPixelEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: SaltoPixelEngine(playerColor: session.players.first?.color ?? Arcade.cyan))
    }

    var body: some View {
        SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.cyan, mandos: ConsolaMandos(
            cruceta: false,
            botones: [ConsolaBoton(boton: .action, letra: "A", texto: "Mantén y suelta", color: session.players.first?.color ?? Arcade.cyan)]
        ))
    }
}
