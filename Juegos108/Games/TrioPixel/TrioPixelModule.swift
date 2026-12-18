import SwiftUI

enum TrioPixelModule: GameModule {
    static let definition = GameDefinition(
        id: "triopixel",
        title: "Trío Pixel",
        tagline: "Junta 3 o más del mismo color",
        symbol: "suit.diamond.fill",
        colors: [Color(hex: 0xFF3DD8), Color(hex: 0x22E0FF)],
        mode: .solo,
        category: .puzzle,
        supportsBots: false,
        rules: "Desliza una ficha hacia su vecina para cambiarlas; vale si se juntan 3 o más del mismo color en fila o columna. Las de arriba caen y pueden armar cadenas que valen el doble, el triple… Con 4 en línea sale un rayo que borra su fila o columna, con una L o una T una bomba de 3 × 3, y con 5 en línea un prisma: cámbialo con una ficha y borra todas las de ese color. Haz todos los puntos que puedas antes de que se acaben las jugadas.",
        makeView: { session in AnyView(TrioPixelView(session: session)) }
    )
}
