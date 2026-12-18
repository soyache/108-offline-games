import SwiftUI

enum RitmoCuboModule: GameModule {
    static let definition = GameDefinition(
        id: "ritmocubo",
        title: "Ritmo Cubo",
        tagline: "Toca para saltar al ritmo y no choques",
        symbol: "square.fill",
        colors: [Color(hex: 0xFF3DD8), Color(hex: 0x3A0A4A)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Tu cubo corre solo. Toca en cualquier parte de la pantalla para saltar; si mantienes el dedo, salta otra vez en cuanto cae. Esquiva los picos, súbete a los bloques (chocar de frente también cuenta), los trampolines amarillos te lanzan alto y los rombos amarillos te dan un salto en el aire si tocas al pasar por ellos. Cada casilla avanzada vale 1 punto, cada estrella \(RitmoCuboEngine.puntosEstrella) y cada nivel superado \(RitmoCuboEngine.puntosNivel) (+\(RitmoCuboEngine.puntosSinChocar) si no chocaste). Tienes \(RitmoCuboEngine.vidasIniciales) vidas; al chocar vuelves a la última bandera. Son \(RitmoCuboNivel.todos.count) niveles y después vuelven, más rápido.",
        makeView: { session in AnyView(RitmoCuboView(session: session)) },
        sprite: [
            "................................",
            "................................",
            "................................",
            "................................",
            "..................MMMMMMMMMM....",
            "..................MWWWWWWWWM....",
            "..................MWKKKKKKWM....",
            "..................MWKMKKMKWM....",
            "..................MWKKKKKKWM....",
            "..................MWKWWWWKWM....",
            "..................MWKKKKKKWM....",
            "..................MWWWWWWWWM....",
            "..................MMMMMMMMMM....",
            ".............M..................",
            "..........M.....................",
            "......M.........................",
            "................................",
            "................................",
            "................................",
            "................................",
            "......W........W.......Y........",
            ".....WRW......WRW.....YWY.......",
            ".....WRW......WRW......Y........",
            "....WRRRW....WRRRW..............",
            "....WRRRW....WRRRW..............",
            "...WRRRRRW..WRRRRRW.............",
            "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
            "SSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSS",
            "SKKKSSSSKKKSSSSKKKSSSSKKKSSSSKKK",
            "SSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSS",
            "................................",
            "................................",
        ]
    )
}

struct RitmoCuboView: View {
    let session: GameSession
    @State private var engine: RitmoCuboEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: RitmoCuboEngine(colorJugador: session.players.first?.color ?? Arcade.magenta))
    }

    var body: some View {
        GeometryReader { proxy in
            // De pie la cancha crece hacia arriba para llenar la pantalla (le resta el marcador de arriba).
            let alto = RitmoCuboEngine.alto(para: CGSize(width: proxy.size.width - 38, height: proxy.size.height - 96))
            let _ = engine.ajusta(alto: alto)
            // Un solo toque: sin controles, toda la pantalla salta.
            SoloArcadeScreen(session: session, engine: engine, frameColor: Arcade.magenta, mandos: ConsolaMandos(tipo: .todoToca))
                .id(alto)
        }
    }
}
