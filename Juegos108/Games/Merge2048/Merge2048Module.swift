import SwiftUI

enum Merge2048Module: GameModule {
    static let definition = GameDefinition(
        id: "2048",
        title: "2048",
        tagline: "Junta fichas hasta llegar a 2048",
        symbol: "square.grid.2x2.fill",
        colors: [Color(hex: 0xFFB000), Color(hex: 0xFF5F3D)],
        mode: .solo,
        category: .puzzle,
        supportsBots: false,
        rules: "Desliza el dedo para mover todas las fichas. Dos fichas iguales que chocan se juntan en una del doble y suman puntos. Tras cada jugada aparece una ficha nueva. Llega a 2048 (y sigue si quieres): la partida termina cuando ya no puedes mover. Tienes 3 deshacer por partida.",
        makeView: { session in AnyView(Merge2048View(session: session)) }
    )
}
