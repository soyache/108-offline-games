import SwiftUI

/// Dónde va cada cosa en pantalla.
///
/// - Normal: la arena ocupa todo; turbo abajo a la izquierda y minimapa abajo a la derecha.
/// - iPhone Duo como laptop (pliegue horizontal): arena arriba, mando abajo (como consola).
/// - iPhone Duo como libro: arena completa, el turbo y el minimapa quedan a cada lado del pliegue.
struct ViborasLayout: Equatable {
    var world: CGRect = .zero
    /// Parte de la arena libre de cámaras y bordes: ahí va el marcador.
    var hud: CGRect = .zero
    var controls: CGRect?
    var boostCenter: CGPoint = .zero
    var boostRadius: CGFloat = 38
    var minimapCenter: CGPoint = .zero
    var minimapRadius: CGFloat = 60

    init(size: CGSize, fold: CGRect?, insets: EdgeInsets = EdgeInsets()) {
        let full = CGRect(origin: .zero, size: size)
        let safe = CGRect(x: insets.leading, y: insets.top,
                          width: max(0, size.width - insets.leading - insets.trailing),
                          height: max(0, size.height - insets.top - insets.bottom))
        world = full
        hud = safe
        let shortSide = min(size.width, size.height)
        boostRadius = min(max(shortSide * 0.09, 32), 46)
        minimapRadius = min(max(shortSide * 0.12, 42), 74)

        if let fold, fold.intersects(full), !fold.isVerticalFold {
            world = CGRect(x: 0, y: 0, width: size.width, height: max(0, fold.minY))
            hud = world.intersection(safe)
            let pad = CGRect(x: 0, y: fold.maxY, width: size.width, height: max(0, size.height - fold.maxY)).intersection(safe)
            controls = pad
            boostRadius = min(max(pad.height * 0.24, 36), 60)
            boostCenter = CGPoint(x: pad.maxX - 28 - boostRadius, y: pad.midY)
        } else {
            boostCenter = CGPoint(x: hud.minX + 22 + boostRadius, y: hud.maxY - 22 - boostRadius)
        }
        minimapCenter = CGPoint(x: hud.maxX - 14 - minimapRadius, y: hud.maxY - 14 - minimapRadius)
    }
}

/// Dedos sobre la pantalla: uno gira (palanca flotante) y el turbo con el botón o un segundo dedo.
@MainActor
final class ViborasInput {
    var steerID: ObjectIdentifier?
    var origin: CGPoint?
    var current: CGPoint?
    var boost = false
    var angle: Double?

    func update(_ touches: [TouchPoint], layout: ViborasLayout) {
        var boosting = false
        var steerTouch: TouchPoint?
        for t in touches {
            let onButton = hypot(t.began.x - layout.boostCenter.x, t.began.y - layout.boostCenter.y) < layout.boostRadius * 1.35
            if onButton { boosting = true; continue }
            if t.id == steerID { steerTouch = t }
        }
        if steerTouch == nil {
            steerTouch = touches.first { t in
                hypot(t.began.x - layout.boostCenter.x, t.began.y - layout.boostCenter.y) >= layout.boostRadius * 1.35
            }
        }
        // Un segundo dedo en cualquier lado también acelera.
        let others = touches.filter { $0.id != steerTouch?.id }.count
        if others > 0 { boosting = true }

        boost = boosting
        if let s = steerTouch {
            steerID = s.id
            origin = s.began
            current = s.location
            let dx = s.location.x - s.began.x, dy = s.location.y - s.began.y
            if hypot(dx, dy) > 9 { angle = atan2(Double(dy), Double(dx)) }
        } else {
            steerID = nil
            origin = nil
            current = nil
        }
    }

    func reset() {
        steerID = nil
        origin = nil
        current = nil
        boost = false
    }
}

struct ViborasView: View {
    let session: GameSession
    @State private var engine: ViborasEngine
    @State private var input = ViborasInput()
    @State private var clock = SoloArcadeClock()
    @State private var paused = false
    @Environment(\.scenePhase) private var scenePhase

    init(session: GameSession) {
        self.session = session
        let p = session.players.first
        _engine = State(initialValue: ViborasEngine(playerName: p?.name ?? "Tú", playerColor: p?.color ?? Color(hex: 0x3DDC84)))
    }

    private var running: Bool { session.isRunning && !paused }

    var body: some View {
        RetroFullBleed { proxy, insets in
            let layout = ViborasLayout(size: proxy.size, fold: proxy.foldFrame, insets: insets)
            TimelineView(.animation(minimumInterval: nil, paused: !running)) { timeline in
                Canvas { ctx, size in
                    let dt = clock.delta(now: timeline.date, paused: !running)
                    if dt > 0 {
                        engine.steer = input.angle
                        engine.boostHeld = input.boost
                        engine.update(dt: dt)
                        if engine.phase == .connecting && engine.time > 2.6 { engine.join() }
                        reportIfOver()
                    }
                    ViborasRenderer(engine: engine, layout: layout, input: input, now: timeline.date.timeIntervalSinceReferenceDate)
                        .drawWorld(ctx)
                }
            }
            // El marcador va en otra capa, sin pixelar, para que la letra se lea nítida.
            .overlay {
                TimelineView(.animation(minimumInterval: nil, paused: !running)) { timeline in
                    Canvas { ctx, _ in
                        ViborasRenderer(engine: engine, layout: layout, input: input, now: timeline.date.timeIntervalSinceReferenceDate)
                            .drawHUD(ctx)
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay {
                MultiTouchSurface { touches in
                    input.update(touches, layout: layout)
                }
            }
            .overlay {
                if paused && session.isPlaying { pauseOverlay }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { paused = true; input.reset() }
        }
        .onChange(of: session.isPaused) { _, isPaused in
            if isPaused { input.reset() }
        }
        .accessibilityElement()
        .accessibilityLabel("Arena de víboras")
        .accessibilityValue("Longitud \(engine.player?.score ?? 0), puesto \(engine.playerRank)")
    }

    private var pauseOverlay: some View {
        Button {
            Haptics.tap()
            paused = false
        } label: {
            VStack(spacing: 12) {
                Text("PAUSA")
                    .font(Theme.titleFont(34))
                    .foregroundStyle(Retro.yellow)
                Text("TOCA PARA VOLVER A LA SALA")
                    .font(Retro.font(13))
                    .foregroundStyle(Retro.cyan)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black.opacity(0.7))
        }
        .buttonStyle(.plain)
    }

    private func reportIfOver() {
        guard engine.phase == .dead, engine.time - engine.deathTime > 2.4, session.isPlaying, clock.markReported() else { return }
        let score = engine.finalScore
        Task { @MainActor in session.finishSolo(score: score) }
    }
}
