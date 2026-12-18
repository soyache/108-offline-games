import SwiftUI

enum TenisMesaModule: GameModule {
    static let definition = GameDefinition(
        id: "tenismesa",
        title: "Tenis de Mesa",
        tagline: "Arrastra la raqueta y empuja la pelota",
        symbol: "figure.table.tennis",
        colors: [Color(hex: 0xFF9D00), Color(hex: 0xFF2E4D)],
        mode: .duel,
        category: .arcade,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Pongan el teléfono en la mesa, cada jugador en un extremo. Arrastra tu raqueta por tu mitad: la pelota sale con la fuerza y la dirección de tu movimiento. Empuja hacia adelante para rematar y barre de lado para darle efecto y que se curve. Para sacar, empuja la pelota. Si pasa tu raqueta, punto para el rival. Gana el primero en llegar a \(TenisMesaMarcador.meta) con 2 de ventaja.",
        makeView: { session in AnyView(TenisMesaView(session: session)) },
        closeButton: .midline
    )
}
