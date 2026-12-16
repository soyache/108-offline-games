import SwiftUI

enum DefensaModule: GameModule {
    static let definition = GameDefinition(
        id: "defensa",
        title: "Defensa Estelar",
        tagline: "Detén las oleadas de naves enemigas",
        symbol: "location.north.fill",
        colors: [Color(hex: 0x4D8BFF), Color(hex: 0x1C0B3A)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Una formación de naves baja poco a poco. Mueve tu nave deslizando el dedo sobre la cancha (dispara mientras tocas) o con el panel de abajo y el botón de disparo. Escóndete detrás de los escudos verdes, que se van rompiendo. Las de arriba valen más y el platillo rosa da puntos extra. Si la formación llega a la línea roja o te quedas sin naves, se acaba. Cada oleada es más rápida.",
        makeView: { session in AnyView(DefensaView(session: session)) }
    )
}

struct DefensaView: View {
    let session: GameSession
    @State private var engine: DefensaEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: DefensaEngine(shipColor: session.players.first?.color ?? Color(hex: 0x38D6FF)))
    }

    var body: some View {
        SoloArcadeScreen(session: session, engine: engine, frameColors: [Color(hex: 0x1C2A6A), Color(hex: 0x2A0B4A)]) { total in
            let size = total.soloArcadeDeckHalf
            SoloArcadeControlDeck(size: total) {
                SoloArcadeTrackpad(hint: "Desliza para mover la nave", tint: Color(hex: 0x4D8BFF)) { fraction in
                    engine.steer(by: fraction)
                }
            } right: {
                SoloArcadeKey(
                    symbol: "scope",
                    caption: "Mantén para disparar",
                    diameter: size.soloArcadeKeySize(fraction: 0.55, min: 56, max: 86),
                    tint: Color(hex: 0xFF5CC8),
                    accessibilityName: "Disparar",
                    onPress: { engine.press(.action) },
                    onRelease: { engine.release(.action) }
                )
            }
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: DefensaModule.definition, players: players, store: store))
        .environment(store)
}
