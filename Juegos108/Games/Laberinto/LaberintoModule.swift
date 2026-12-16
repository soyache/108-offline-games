import SwiftUI

enum LaberintoModule: GameModule {
    static let definition = GameDefinition(
        id: "laberinto",
        title: "Laberinto",
        tagline: "Come todos los puntos sin que te atrapen",
        symbol: "circle.grid.3x3.fill",
        colors: [Color(hex: 0xFFC733), Color(hex: 0x4D8BFF)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Recorre el laberinto comiendo todos los puntos. Cuatro fantasmas te persiguen, cada uno a su manera. Las pastillas grandes los asustan por unos segundos: mientras estén azules puedes comértelos y cada uno vale el doble que el anterior. Muévete con las flechas o deslizando el dedo; puedes elegir la vuelta antes de llegar a la esquina. Los túneles de los lados te llevan al otro extremo. Tienes \(LaberintoEngine.startLives) vidas.",
        makeView: { session in AnyView(LaberintoView(session: session)) }
    )
}

struct LaberintoView: View {
    let session: GameSession
    @State private var engine: LaberintoEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: LaberintoEngine(playerColor: session.players.first?.color ?? Color(hex: 0xFFD23F)))
    }

    var body: some View {
        SoloArcadeScreen(session: session, engine: engine, frameColors: [Color(hex: 0x1A2A8A), Color(hex: 0x0A0E2A)]) { size in
            SoloArcadeDPad(
                engine: engine,
                size: size.soloArcadeKeySize(fraction: 0.95, min: 120, max: 210),
                tint: Color(hex: 0x4D8BFF)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: LaberintoModule.definition, players: players, store: store))
        .environment(store)
}
