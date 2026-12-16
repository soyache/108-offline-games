import SwiftUI

enum LightCyclesModule: GameModule {
    static let definition = GameDefinition(
        id: "snakeduelo",
        title: "Snake duelo",
        tagline: "Motos de luz: encierra a tu rival",
        symbol: "point.topleft.down.curvedto.point.bottomright.up.fill",
        colors: [Color(hex: 0xB65CFF), Color(hex: 0x1B1F6B)],
        mode: .duel,
        category: .arcade,
        seating: .faceToFace,
        supportsBots: true,
        rules: "Pongan el teléfono en la mesa, cada uno en un extremo. Tu moto avanza sola y deja una estela de luz; desliza el dedo en tu mitad de la pantalla (arriba, abajo, izquierda o derecha) para girar. Si chocas con una estela o con el borde, pierdes la ronda. Gana el primero en llevarse \(LightCyclesGame.roundsToWin) rondas.",
        makeView: { session in AnyView(LightCyclesView(session: session)) },
        closeButton: .midline
    )
}
