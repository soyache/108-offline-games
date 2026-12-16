import SwiftUI

enum EscuadronModule: GameModule {
    static let definition = GameDefinition(
        id: "escuadron",
        title: "Escuadrón 5",
        tagline: "Cinco naves y solo una queda en pie",
        symbol: "airplane",
        colors: [Color(hex: 0x4D8BFF), Color(hex: 0x1A0B4A)],
        mode: .duel,
        category: .arcade,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Cinco naves en una arena espacial sin bordes: lo que sale por un lado entra por el otro. Cada jugador mueve su nave con la palanca (apunta hacia donde quieres ir) y dispara con el botón rojo. Hay 3 naves más de la computadora. Cada nave aguanta \(EscuadronEngine.maxHP) impactos. Gana quien quede en pie; si caen los dos jugadores, gana el que aguantó más. Contra la computadora, la dificultad elegida vale para todas las naves enemigas.",
        makeView: { session in AnyView(EscuadronView(session: session)) },
        closeButton: .midline
    )
}
