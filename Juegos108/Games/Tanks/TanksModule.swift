import SwiftUI

enum TanksModule: GameModule {
    static let definition = GameDefinition(
        id: "tanques",
        title: "Tanques",
        tagline: "Ángulo, potencia… y viento",
        symbol: "scope",
        colors: [Color(hex: 0x8C6A3F), Color(hex: 0x3E5C2B)],
        mode: .duel,
        category: .arcade,
        seating: .turns,
        supportsBots: true,
        rules: "Por turnos, cada tanque dispara al otro. Elige el ángulo y la potencia con los controles o arrastrando el dedo desde tu tanque, y pulsa ¡Fuego! Cuidado con el viento, que cambia en cada turno, y con las montañas. Las explosiones abren cráteres. Cada tanque tiene \(TanksWorld.maxHP) de vida: gana quien deje al otro en cero.",
        makeView: { session in AnyView(TanksView(session: session)) }
    )
}
