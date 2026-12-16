import SwiftUI

enum BattleshipModule: GameModule {
    static let definition = GameDefinition(
        id: "battleship",
        title: "Batalla naval",
        tagline: "Encuentra y hunde la flota rival",
        symbol: "scope",
        colors: [Color(hex: 0x1593C9), Color(hex: 0x0B3C6E)],
        mode: .duel,
        category: .board,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Cada jugador tiene una flota escondida de 5 barcos (5, 4, 3, 3 y 2 casillas) en un mar de 10×10; los barcos no se tocan. Antes de empezar acomoda los tuyos: arrástralos para moverlos y tócalos para girarlos. Por turnos, dispara a una casilla del mar rival: agua, tocado o hundido. Gana quien hunda primero toda la flota rival. Entre dos personas, pongan el teléfono en medio y siéntese cada quien en un extremo. Primero acomoda uno y luego el otro, sin mirar. Después la flota propia queda oculta: para verla, arrastra la perilla hasta el otro lado y sostenla.",
        makeView: { session in AnyView(BattleshipView(session: session)) }
    )
}
