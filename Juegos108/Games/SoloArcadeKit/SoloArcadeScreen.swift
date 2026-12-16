import SwiftUI

/// Reloj de la partida: calcula `dt` entre cuadros y recuerda si ya se reportó el final.
final class SoloArcadeClock {
    private var last: Date?
    private(set) var reported = false

    func delta(now: Date, paused: Bool) -> Double {
        guard !paused else {
            last = nil
            return 0
        }
        defer { last = now }
        guard let last else { return 0 }
        return min(max(now.timeIntervalSince(last), 0), 1.0 / 20.0)
    }

    func markReported() -> Bool {
        guard !reported else { return false }
        reported = true
        return true
    }
}

/// Dónde va cada cosa: cancha, marcador y controles.
///
/// - iPhone Duo como laptop (pliegue horizontal): cancha arriba, controles abajo (como consola de bolsillo).
/// - iPhone Duo como libro (pliegue vertical): marcador y controles a la izquierda, cancha a la derecha.
/// - Sin pliegue, pantalla alta: marcador arriba, cancha al centro, controles abajo.
/// - Sin pliegue, pantalla ancha: marcador y controles en una columna, cancha al lado.
struct SoloArcadeLayoutPlan: Equatable {
    var field: CGRect = .zero
    var hud: CGRect = .zero
    var controls: CGRect = .zero
    /// Marcador en columna (true) o en una tira horizontal (false).
    var hudVertical = false

    /// Espacio libre arriba a la izquierda para el botón de salir de `GameHostView`.
    static let exitButtonSpace: CGFloat = 66
    static let hudStripHeight: CGFloat = 50
    /// Con el Duo abierto sobra ancho: la tira crece para que los datos se lean de lejos.
    static let roomyStripHeight: CGFloat = 74
    static func stripHeight(width: CGFloat) -> CGFloat { width >= 600 ? roomyStripHeight : hudStripHeight }

    /// `aspect` es ancho / alto de la cancha: en pantalla ancha, lo que la cancha no usa es para los controles.
    /// `salir`: espacio para el botón de salir (casi nada si está en la barra lateral del Duo).
    init(size: CGSize, fold: CGRect?, aspect: CGFloat? = nil, salir: CGFloat = Self.exitButtonSpace) {
        let r = CGRect(origin: .zero, size: size)
        guard size.width > 0, size.height > 0 else { return }
        let gap: CGFloat = 10
        let strip = Self.stripHeight(width: size.width)

        if let fold, fold.intersects(r) {
            if fold.isVerticalFold {
                let left = CGRect(x: 0, y: 0, width: max(0, fold.minX), height: size.height)
                let right = CGRect(x: fold.maxX, y: 0, width: max(0, size.width - fold.maxX), height: size.height)
                column(in: left.insetBy(dx: gap, dy: 0), salir: salir)
                field = right.insetBy(dx: gap, dy: gap)
            } else {
                let top = CGRect(x: 0, y: 0, width: size.width, height: max(0, fold.minY))
                let bottom = CGRect(x: 0, y: fold.maxY, width: size.width, height: max(0, size.height - fold.maxY))
                hud = CGRect(x: salir, y: 0, width: max(0, size.width - salir - gap), height: strip)
                field = CGRect(x: gap, y: hud.maxY + 4, width: size.width - gap * 2, height: max(0, top.maxY - hud.maxY - 4 - gap))
                controls = bottom.insetBy(dx: gap * 1.5, dy: gap)
            }
            return
        }

        if size.height >= size.width * 1.1 {
            hud = CGRect(x: salir, y: 0, width: max(0, size.width - salir - gap), height: strip)
            let controlsHeight = min(max(size.height * 0.25, 150), 250)
            controls = CGRect(x: gap, y: size.height - controlsHeight, width: size.width - gap * 2, height: controlsHeight - gap)
            field = CGRect(x: gap, y: hud.maxY + 4, width: size.width - gap * 2, height: max(0, controls.minY - hud.maxY - 4 - gap))
        } else {
            let spare = aspect.map { size.width - gap * 3 - size.height * $0 } ?? size.width * 0.3
            let columnWidth = min(max(spare, size.width * 0.3, 180), 320)
            column(in: CGRect(x: gap, y: 0, width: columnWidth, height: size.height), salir: salir)
            field = CGRect(x: columnWidth + gap * 2, y: gap, width: max(0, size.width - columnWidth - gap * 3), height: size.height - gap * 2)
        }
    }

    /// Columna lateral: marcador arriba (debajo del botón de salir) y controles abajo.
    private mutating func column(in rect: CGRect, salir: CGFloat) {
        hudVertical = true
        let top = rect.minY + salir
        let hudHeight = min(max(rect.height * 0.36, 150), 260)
        hud = CGRect(x: rect.minX, y: top, width: rect.width, height: min(hudHeight, max(0, rect.height - top)))
        let controlsTop = hud.maxY + 8
        controls = CGRect(x: rect.minX, y: controlsTop, width: rect.width, height: max(0, rect.maxY - controlsTop - 10))
    }
}

/// Pantalla completa de un juego arcade de un jugador: cancha + marcador + controles,
/// pausa automática al salir de la app y reporte del puntaje al terminar.
struct SoloArcadeScreen<Engine: SoloArcadeEngine, Controls: View>: View {
    let session: GameSession
    let engine: Engine
    /// Color del marco de la cancha.
    var frameColor: Color
    var controls: (CGSize) -> Controls

    init(
        session: GameSession,
        engine: Engine,
        frameColor: Color = Arcade.blue,
        @ViewBuilder controls: @escaping (CGSize) -> Controls
    ) {
        self.session = session
        self.engine = engine
        self.frameColor = frameColor
        self.controls = controls
    }

    @State private var clock = SoloArcadeClock()
    @State private var paused = false
    @State private var swipeAnchor: CGPoint?
    @State private var didSwipe = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.barraLateral) private var barraLateral

    private var running: Bool { session.isRunning && !paused }

    var body: some View {
        GeometryReader { proxy in
            let plan = SoloArcadeLayoutPlan(size: proxy.size, fold: proxy.foldFrame, aspect: engine.fieldSize.width / max(1, engine.fieldSize.height),
                                            salir: barraLateral ? 10 : SoloArcadeLayoutPlan.exitButtonSpace)
            ZStack(alignment: .topLeading) {
                field
                    .frame(width: plan.field.width, height: plan.field.height)
                    .position(x: plan.field.midX, y: plan.field.midY)

                SoloArcadeHUD(session: session, engine: engine, vertical: plan.hudVertical, paused: $paused, running: running)
                    .frame(width: plan.hud.width, height: plan.hud.height)
                    .position(x: plan.hud.midX, y: plan.hud.midY)

                controls(plan.controls.size)
                    .frame(width: plan.controls.width, height: plan.controls.height)
                    .position(x: plan.controls.midX, y: plan.controls.midY)
                    .allowsHitTesting(running)
                    .opacity(paused ? 0.5 : 1)
            }
            .animation(.linear(duration: 0.14), value: plan)
        }
        .barraDuo([
            AccionBarra(titulo: paused ? "Seguir" : "Pausa", simbolo: paused ? "play.fill" : "pause.fill", encendido: paused) {
                paused.toggle()
            },
        ])
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { paused = true }
        }
        .onChange(of: running) { _, running in
            // Un botón apretado al abrirse un aviso no debe quedarse trabado.
            if !running { SoloArcadeButton.allCases.forEach(engine.release) }
        }
    }

    // MARK: Cancha

    private var field: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !running)) { timeline in
            ZStack {
                // Las figuras van en píxeles gordos; los textos, nítidos encima.
                Canvas { [date = timeline.date] ctx, size in
                    let dt = clock.delta(now: date, paused: !running)
                    if dt > 0 {
                        engine.update(dt: dt)
                        engine.fx.avanza(dt)
                    }
                    reportIfOver()
                    guard let (c, rect) = fieldContext(ctx, size: size) else { return }
                    engine.draw(c)
                    engine.fx.dibuja(c)
                    ctx.stroke(Path(rect.insetBy(dx: -2, dy: -2)), with: .color(frameColor), lineWidth: 4)
                }
                .pixelated(3)
                .allowsHitTesting(false)
                Canvas { [date = timeline.date] ctx, size in
                    _ = date
                    if let (c, _) = fieldContext(ctx, size: size) { engine.drawText(c) }
                }
            }
        }
        .overlay {
            GeometryReader { proxy in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(fieldGesture(size: proxy.size))
            }
        }
        .overlay {
            if paused && session.isPlaying {
                pauseOverlay
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Cancha de \(session.definition.title)")
        .accessibilityValue("\(engine.score) puntos")
    }

    /// La cancha dentro de su espacio, dejando lugar para el marco.
    private func fieldRect(_ size: CGSize) -> CGRect {
        SoloArcadeFit.rect(engine.fieldSize, in: CGSize(width: size.width - 8, height: size.height - 8)).offsetBy(dx: 4, dy: 4)
    }

    /// Contexto recortado y escalado a las coordenadas lógicas del motor.
    private func fieldContext(_ ctx: GraphicsContext, size: CGSize) -> (GraphicsContext, CGRect)? {
        let rect = fieldRect(size)
        guard rect.width > 0 else { return nil }
        var c = ctx
        c.clip(to: Path(rect))
        c.translateBy(x: rect.minX, y: rect.minY)
        c.scaleBy(x: rect.width / engine.fieldSize.width, y: rect.height / engine.fieldSize.height)
        return (c, rect)
    }

    private var pauseOverlay: some View {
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
        .transition(.opacity)
        .accessibilityLabel("Seguir jugando")
    }

    private func fieldGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard running else { return }
                if engine.aimsWithTouch {
                    engine.fieldAim(x: aimFraction(value.location, size: size), touching: true)
                }
                let anchor = swipeAnchor ?? value.startLocation
                let dx = value.location.x - anchor.x
                let dy = value.location.y - anchor.y
                if max(abs(dx), abs(dy)) > 26 {
                    let direction: SoloArcadeButton = abs(dx) > abs(dy)
                        ? (dx > 0 ? .right : .left)
                        : (dy > 0 ? .down : .up)
                    engine.fieldSwipe(direction)
                    swipeAnchor = value.location
                    didSwipe = true
                } else if swipeAnchor == nil {
                    swipeAnchor = anchor
                }
            }
            .onEnded { value in
                defer {
                    swipeAnchor = nil
                    didSwipe = false
                }
                if engine.aimsWithTouch {
                    engine.fieldAim(x: aimFraction(value.location, size: size), touching: false)
                }
                guard running else { return }
                let moved = hypot(value.translation.width, value.translation.height)
                if !didSwipe && moved < 14 {
                    engine.fieldTap()
                }
            }
    }

    private func aimFraction(_ point: CGPoint, size: CGSize) -> CGFloat {
        let rect = fieldRect(size)
        guard rect.width > 0 else { return 0.5 }
        return min(1, max(0, (point.x - rect.minX) / rect.width))
    }

    private func reportIfOver() {
        guard engine.isOver, session.isPlaying, clock.markReported() else { return }
        let finalScore = engine.score
        Task { @MainActor in
            guard await session.wait(.milliseconds(1300)) else { return }
            session.finishSolo(score: finalScore)
        }
    }
}

// MARK: - Marcador

struct SoloArcadeHUD<Engine: SoloArcadeEngine>: View {
    let session: GameSession
    let engine: Engine
    let vertical: Bool
    @Binding var paused: Bool
    let running: Bool

    @Environment(ProfileStore.self) private var store: ProfileStore?

    private var player: Player? { session.players.first }

    private var best: Int? {
        guard let id = player?.participant.profileID, let profile = store?.profile(id) else { return nil }
        return profile.stats(for: session.definition.id).bestScore
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !running)) { _ in
            content
        }
        .onGeometryChange(for: Bool.self) { !vertical && $0.size.height > 60 } action: { roomy = $0 }
    }

    @State private var roomy = false
    @Environment(\.barraLateral) private var barraLateral

    @ViewBuilder private var content: some View {
            if vertical {
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            playerChip
                            Spacer(minLength: 4)
                            pauseButton
                        }
                        scoreBlock
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) { stats }
                    }
                    // Duo cerrado: los puntos junto a la pausa y los datos en una sola fila.
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            scoreBlock
                            Spacer(minLength: 4)
                            pauseButton
                        }
                        HStack(spacing: 6) { stats }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .arcadeFrame(Arcade.darkGray)
            } else {
                HStack(spacing: roomy ? 16 : 10) {
                    scoreBlock
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { strip(includeBest: true, includePlayer: true) }
                        HStack(spacing: 8) { strip(includeBest: true, includePlayer: false) }
                        HStack(spacing: 8) { strip(includeBest: false, includePlayer: false) }
                    }
                    Spacer(minLength: 0)
                    pauseButton
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
    }

    @ViewBuilder private var stats: some View {
        if let best { stat(SoloArcadeHUDItem(title: "Récord", value: "\(max(best, engine.score))", symbol: "crown.fill")) }
        ForEach(engine.hudItems) { stat($0) }
    }

    @ViewBuilder private func strip(includeBest: Bool, includePlayer: Bool) -> some View {
        if includeBest, let best {
            compactStat(SoloArcadeHUDItem(title: "Récord", value: "\(max(best, engine.score))", symbol: "crown.fill"))
        }
        ForEach(engine.hudItems) { compactStat($0) }
        if includePlayer { playerChip }
    }

    @ViewBuilder private var playerChip: some View {
        if let player {
            HStack(spacing: 6) {
                PlayerAvatar(player: player, size: roomy ? 40 : 26)
                Text(player.name)
                    .font(Arcade.font(roomy ? 20 : 13))
                    .foregroundStyle(player.color)
                    .lineLimit(1)
            }
        }
    }

    private var scoreBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("PUNTOS")
                .font(Arcade.font(roomy ? 17 : 13))
                .foregroundStyle(Theme.secondaryText)
            Text("\(engine.score)")
                .font(Theme.titleFont(vertical || roomy ? 33 : 23))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private func stat(_ item: SoloArcadeHUDItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title.uppercased())
                .font(Arcade.font(10))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .fixedSize()
            HStack(spacing: 4) {
                if let symbol = item.symbol {
                    ArcadeSymbol(systemName: symbol)
                        .font(Arcade.font(10))
                        .foregroundStyle(Theme.accent)
                }
                Text(item.value)
                    .font(Arcade.font(17))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .arcadeFrame(Arcade.darkGray, lineWidth: 2)
    }

    private func compactStat(_ item: SoloArcadeHUDItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(item.title.uppercased())
                .font(Arcade.font(roomy ? 13 : 10))
                .foregroundStyle(Theme.secondaryText)
            HStack(spacing: 3) {
                if let symbol = item.symbol {
                    ArcadeSymbol(systemName: symbol)
                        .font(.system(size: roomy ? 16 : 10, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
                Text(item.value)
                    .font(Arcade.font(roomy ? 23 : 13))
                    .foregroundStyle(.white)
            }
        }
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .arcadeFrame(Arcade.darkGray, lineWidth: 2)
    }

    /// Con el Duo plegado la pausa está en la barra lateral.
    @ViewBuilder private var pauseButton: some View {
        if !barraLateral { botonPausa }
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
}
