import SwiftUI

enum SerpienteModule: GameModule {
    static let definition = GameDefinition(
        id: "serpiente",
        title: "Serpiente",
        tagline: "Come, crece y no te muerdas",
        symbol: "scribble.variable",
        colors: [Color(hex: 0x3DDC84), Color(hex: 0x0B7A55)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Guía a la serpiente con las flechas o deslizando el dedo sobre la cancha. Cada manzana suma \(SerpienteEngine.foodPoints) puntos, te hace más larga y un poco más rápida. Cada 5 manzanas aparece una estrella dorada de \(SerpienteEngine.bonusPoints) puntos que desaparece en unos segundos. Si chocas con la pared o contigo, se acaba.",
        makeView: { session in AnyView(SerpienteView(session: session)) }
    )
}

struct SerpienteView: View {
    let session: GameSession
    @State private var engine: SerpienteEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: SerpienteEngine(color: session.players.first?.color ?? Color(hex: 0x3DDC84)))
    }

    var body: some View {
        SoloArcadeScreen(session: session, engine: engine, frameColors: [Color(hex: 0x0B5A3A), Color(hex: 0x123A2A)]) { size in
            SoloArcadeDPad(
                engine: engine,
                size: size.soloArcadeKeySize(fraction: 0.95, min: 120, max: 210),
                tint: session.players.first?.color ?? Color(hex: 0x3DDC84)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id))]
    return GameHostView(session: GameSession(definition: SerpienteModule.definition, players: players, store: store))
        .environment(store)
}
