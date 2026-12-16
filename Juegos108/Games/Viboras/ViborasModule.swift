import SwiftUI

enum ViborasModule: GameModule {
    static let definition = GameDefinition(
        id: "viboras",
        title: "Víboras Arena",
        tagline: "Partida \"en línea\" contra 22 jugadores",
        symbol: "point.topleft.down.to.point.bottomright.curvepath.fill",
        colors: [Color(hex: 0xFF5CC8), Color(hex: 0x3A1D8F)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Entras a una sala con otras 22 víboras. Desliza el dedo en cualquier parte para girar y mantén el botón de turbo (o pon un segundo dedo) para acelerar, aunque eso te hace perder tamaño. Come las bolitas de luz para crecer. Si tu cabeza toca el cuerpo de otra víbora, quedas eliminado; si otra choca contra ti, se convierte en comida. ¡Llega al primer lugar de la clasificación!",
        makeView: { session in AnyView(ViborasView(session: session)) }
    )
}
