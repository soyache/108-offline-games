import SwiftUI

enum MemoryMatchModule: GameModule {
    static let definition = GameDefinition(
        id: "memory",
        title: "Memoria",
        tagline: "Encuentra todas las parejas",
        symbol: "rectangle.on.rectangle.angled.fill",
        colors: [Color(hex: 0xFF7AD9), Color(hex: 0x7A3DFF)],
        mode: .solo,
        category: .puzzle,
        supportsBots: false,
        rules: "Voltea dos cartas por turno. Si son iguales se quedan descubiertas; si no, se vuelven a tapar. Encuentra todas las parejas con los menos intentos y en el menor tiempo posible. Las rachas de aciertos dan puntos extra.",
        makeView: { session in AnyView(MemoryMatchView(session: session)) }
    )
}
