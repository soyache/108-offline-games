import SwiftUI

enum AleteoModule: GameModule {
    static let definition = GameDefinition(
        id: "aleteo",
        title: "Aleteo Neón",
        tagline: "Toca para aletear entre las torres",
        symbol: "bird.fill",
        colors: [Color(hex: 0xFF3DD8), Color(hex: 0x0A1470)],
        mode: .solo,
        category: .arcade,
        supportsBots: false,
        rules: "Toca en cualquier parte de la pantalla para que el murciélago aletee; si no tocas, cae. Pasa por el hueco de cada torre de neón: cada torre vale 1 punto. Las gemas amarillas entre torres dan \(AleteoEngine.puntosGema) extra. Cada torre que cruzas el camino va más rápido y el hueco se cierra un poco, y desde la torre \(AleteoEngine.torresMovilesDesde) algunas suben y bajan. Si chocas con una torre o con el piso, se acaba.",
        makeView: { session in AnyView(AleteoView(session: session)) },
        sprite: [
            "................................",
            "...........................CCCC.",
            "...........................CWWC.",
            "..........................CCCCCC",
            "...........................C..C.",
            "...........................C..C.",
            "...........................C..C.",
            "...........................C..C.",
            "..P...........P............C..C.",
            "..PP.........PP............C..C.",
            "..PPP..P...P.PPP...........C..C.",
            "...PPP.PPPPP.PPP...........C..C.",
            "....PPPPWPWPPPP............CCCC.",
            ".....PPPKPKPPP..............Y...",
            "........PPP................YYY..",
            ".........P................YYYYY.",
            "...........................YYY..",
            "............................Y...",
            "................................",
            "...........................CCCC.",
            "..........................CCCCCC",
            "...........................CWWC.",
            "...........................C..C.",
            "...........................C..C.",
            "...........................C..C.",
            "...SS......SS......SS......C..C.",
            "..SSSS....SSSS....SSSS.....C..C.",
            "MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
            "S...S...S...S...S...S...S...S...",
            ".S...S...S...S...S...S...S...S..",
            "..S...S...S...S...S...S...S...S.",
            "................................",
        ]
    )
}

/// Pantalla de juego: toda la pantalla es el botón (aletear). El marcador va arriba a la derecha
/// para dejar libre la esquina del botón de salir.
struct AleteoView: View {
    let session: GameSession
    @State private var engine: AleteoEngine
    @State private var clock = SoloArcadeClock()
    @State private var paused = false
    @State private var tocando = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.barraLateral) private var barraLateral
    @Environment(ProfileStore.self) private var store: ProfileStore?

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: AleteoEngine(color: session.players.first?.color ?? Arcade.magenta))
    }

    private var running: Bool { session.isRunning && !paused }

    private var record: Int? {
        guard let id = session.players.first?.participant.profileID, let profile = store?.profile(id) else { return nil }
        return profile.stats(for: session.definition.id).bestScore
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            cancha
            marcador
                .padding(.top, 8)
                .padding(.trailing, 10)
            if paused && session.isPlaying { pausa }
        }
        .background(Color.black)
        .barraDuo([
            AccionBarra(titulo: paused ? "Seguir" : "Pausa", simbolo: paused ? "play.fill" : "pause.fill", encendido: paused) {
                paused.toggle()
            },
        ])
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { paused = true }
        }
    }

    // MARK: Cancha (toda es zona de toque)

    private var cancha: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !running)) { timeline in
            ZStack {
                Canvas { [date = timeline.date] ctx, size in
                    guard size.height > 0 else { return }
                    let escala = size.height / AleteoEngine.alto
                    engine.ajusta(ancho: size.width / escala)
                    let dt = clock.delta(now: date, paused: !running)
                    if dt > 0 {
                        engine.update(dt: dt)
                        engine.fx.avanza(dt)
                    }
                    reportaSiTermino()
                    var c = ctx
                    c.scaleBy(x: escala, y: escala)
                    engine.draw(c)
                    engine.fx.dibuja(c)
                }
                .pixelated(3)
                Canvas { [date = timeline.date] ctx, size in
                    _ = date
                    guard size.height > 0 else { return }
                    var c = ctx
                    let escala = size.height / AleteoEngine.alto
                    c.scaleBy(x: escala, y: escala)
                    engine.drawText(c)
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            // Aletea al apoyar el dedo (no al soltarlo), para que responda al instante.
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !tocando else { return }
                    tocando = true
                    if running { engine.toque() }
                }
                .onEnded { _ in tocando = false }
        )
        .accessibilityElement()
        .accessibilityLabel("Cancha de Aleteo Neón")
        .accessibilityValue("\(engine.score) puntos")
        .accessibilityAddTraits(.allowsDirectInteraction)
    }

    // MARK: Marcador

    private var marcador: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !running)) { _ in
            HStack(spacing: 8) {
                if let record {
                    dato("RÉCORD", "\(max(record, engine.score))", tamano: 15)
                }
                dato("PUNTOS", "\(engine.score)", tamano: 26)
                if !barraLateral { botonPausa }
            }
        }
    }

    private func dato(_ titulo: String, _ valor: String, tamano: CGFloat) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(titulo)
                .font(Arcade.font(10))
                .foregroundStyle(Theme.secondaryText)
            Text(valor)
                .font(Arcade.font(tamano))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .arcadeFrame(Arcade.darkGray, lineWidth: 2)
    }

    private var botonPausa: some View {
        Button {
            Haptics.tap()
            Sonido.play(.toque, notas: paused ? 4 : -4)
            paused.toggle()
        } label: {
            ArcadeSymbol(systemName: paused ? "play.fill" : "pause.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 44, height: 44)
                .arcadeFrame(.white)
        }
        .accessibilityLabel(paused ? "Seguir" : "Pausa")
        .disabled(!session.isPlaying)
    }

    private var pausa: some View {
        Button {
            Haptics.tap()
            Sonido.play(.toque, notas: 4)
            paused = false
        } label: {
            VStack(spacing: 10) {
                ArcadeSymbol(systemName: "play.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(Theme.accent)
                Text("Pausa")
                    .font(Theme.titleFont(28))
                    .foregroundStyle(.white)
                Text("Toca para seguir")
                    .font(Arcade.font(13))
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black.opacity(0.8), in: Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Seguir jugando")
    }

    private func reportaSiTermino() {
        guard engine.isOver, session.isPlaying, clock.markReported() else { return }
        let final = engine.score
        Task { @MainActor in
            guard await session.wait(.milliseconds(900)) else { return }
            session.finishSolo(score: final)
        }
    }
}
