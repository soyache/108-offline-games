import SwiftUI

enum RompecuadrosModule: GameModule {
    static let definition = GameDefinition(
        id: "rompecuadros",
        title: "Rompecuadros",
        tagline: "Destruye cuadros famosos con un enjambre de bolas",
        symbol: "paintpalette.fill",
        colors: [Color(hex: 0xFFE100), Color(hex: 0xFF3DD8)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Cada nivel es un cuadro famoso hecho de \(RompecuadrosEngine.columns * RompecuadrosEngine.rows) ladrillos: La Gioconda, La noche estrellada, La joven de la perla, El grito y más. Mueve la paleta deslizando el dedo y toca para lanzar. Atrapa las cápsulas: x2, x3 y x5 multiplican TODAS las bolas en juego (y se pueden volver a multiplicar), +8 lanza una lluvia de bolas, <> ensancha la paleta, F vuelve las bolas de fuego (atraviesan todo) y +1 es una vida. Mete las bolas detrás del muro para que se coman el cuadro. Cuando queda muy poco, el resto se derrumba solo. Pierdes una vida cuando caen todas las bolas; tienes \(RompecuadrosEngine.startLives).",
        makeView: { session in AnyView(RompecuadrosView(session: session)) },
        sprite: [
            "YYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYY",
            "YYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYY",
            "YYGGGGGGGGGGGGGGGGGGGG........YY",
            "YYGGGGGGGGGGGGDDDDGGGG........YY",
            "YYGGGGGGGGGGDDDDDDDDGG..WW....YY",
            "YYGGGGGGGGGDDDDDDDDDDG..WW....YY",
            "YYGGGGGGGGDDDDDOODDDDD........YY",
            "YYGGGGGGGDDDDOOOOOODDDD.......YY",
            "YYGGGGGGGDDDOOOOOOOODDD.......YY",
            "YYGGGGGGGDDDOOOOOOOODDDGGGGGGGYY",
            "YYGGGGGGDDDOOOOOOOOOODDDGGGGGGYY",
            "YYGGGGGGDDDOOOOOOOOOODDDGGGGGGYY",
            "YYGGGGGGDDDOOKKOOOKKODDDGGGGGGYY",
            "YYGGGGGGDDDOOOOOOOOOODDDGGGGGGYY",
            "YYGGGGGGDDDOOOOOOOOOODDDGGGGGGYY",
            "YYGGGGGGDDDOOOOOOOOOODDDGGGGGGYY",
            "YYGGGGGGDDDDOOOOOOOODDDDGGGGGGYY",
            "YYGGGGGGDDDDOODDDDDODDDDGGGGGGYY",
            "YYGGGGGGDDDDDOOOOOODDDDDGGGGGGYY",
            "YYGGGGGGDDDDDDDOODDDDDDDGGGGGGYY",
            "YYGGGGGGDDDDDDDDDDDDDDDDGGGGGGYY",
            "YYGGGGGGDDDDDOOOOOOODDDDGGGGGGYY",
            "YYGGGGGGDKKKKKOOOOOKKKKKGGGGGGYY",
            "YYGGGGGGKKKKKKKOOOKKKKKKKGGGGGYY",
            "YYGGGGGKKKKKKKKKOKKKKKKKKKGGGGYY",
            "YYGGGGKKKKKKKKKKKKKKKKKKKKKGGGYY",
            "YYGGKKKKKKOOOOOOOOOOOOKKKKKKKGYY",
            "YYGKKKKKKKOOOOOOOOOOOOKKKKKKKKYY",
            "YYKKKKKKKKOOOOOOOOOOOOKKKKKKKKYY",
            "YYKKKKKKKKKKKKKKKKKKKKKKKKKKKKYY",
            "YYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYY",
            "YYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYY",
        ]
    )
}

struct RompecuadrosView: View {
    let session: GameSession
    @State private var engine: RompecuadrosEngine

    init(session: GameSession) {
        self.session = session
        let engine = RompecuadrosEngine(paddleColor: session.players.first?.color ?? Arcade.cyan)
        #if DEBUG
        engine.demo = UserDefaults.standard.bool(forKey: "demoEnjambre")
        #endif
        _engine = State(initialValue: engine)
    }

    var body: some View {
        SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.yellow) { total in
            let size = total.soloArcadeDeckHalf
            SoloArcadeControlDeck(size: total) {
                SoloArcadeTrackpad(hint: "Desliza para mover la paleta", tint: Arcade.yellow) { fraction in
                    engine.steer(by: fraction)
                } onTap: {
                    engine.launch()
                }
            } right: {
                SoloArcadeKey(
                    symbol: "arrow.up.circle",
                    caption: "Lanzar",
                    diameter: size.soloArcadeKeySize(fraction: 0.55, min: 56, max: 86),
                    tint: Arcade.magenta,
                    accessibilityName: "Lanzar la bola",
                    onPress: { engine.launch() }
                )
            }
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: RompecuadrosModule.definition, players: players, store: store))
        .environment(store)
}
