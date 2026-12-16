import SwiftUI

/// Palanca y botón de disparo de un jugador.
struct EscuadronPad: Equatable {
    var seat: Int
    var stick: CGPoint
    var stickRadius: CGFloat
    var fire: CGPoint
    var fireRadius: CGFloat
    /// Hacia dónde lee el jugador (0 = de abajo hacia arriba, π = sentado enfrente).
    var rotation: Double
}

/// Reparto de la pantalla.
///
/// - Contra la computadora: palanca abajo a la izquierda y disparo abajo a la derecha. Con el iPhone
///   Duo como laptop, la arena va arriba y el mando abajo, como consola de bolsillo.
/// - Dos personas: cada una en un extremo del teléfono con su palanca y su botón en sus esquinas.
struct EscuadronLayout: Equatable {
    var arena: CGRect = .zero
    var console: CGRect?
    var pads: [EscuadronPad] = []

    init(size full: CGSize, fold: CGRect?, humanSeats: [Int], insets: EdgeInsets) {
        // La arena ocupa toda la pantalla; los mandos van dentro de la zona segura.
        let safe = CGRect(x: insets.leading, y: insets.top,
                          width: max(0, full.width - insets.leading - insets.trailing),
                          height: max(0, full.height - insets.top - insets.bottom))
        let localFold = fold.map { $0.offsetBy(dx: -safe.minX, dy: -safe.minY) }
        self.init(size: safe.size, fold: localFold, humanSeats: humanSeats)
        let dx = safe.minX, dy = safe.minY
        pads = pads.map { p in
            var p = p
            p.stick = CGPoint(x: p.stick.x + dx, y: p.stick.y + dy)
            p.fire = CGPoint(x: p.fire.x + dx, y: p.fire.y + dy)
            return p
        }
        if let c = console {
            arena = CGRect(x: 0, y: 0, width: full.width, height: c.minY + dy)
            console = c.offsetBy(dx: dx, dy: dy)
        } else {
            arena = CGRect(origin: .zero, size: full)
        }
    }

    private init(size: CGSize, fold: CGRect?, humanSeats: [Int]) {
        let full = CGRect(origin: .zero, size: size)
        arena = full
        guard size.width > 0, size.height > 0 else { return }
        let short = min(size.width, size.height)
        let stickR = min(max(short * 0.12, 40), 64)
        let fireR = stickR * 0.8
        let m: CGFloat = 18
        let solo = humanSeats.count <= 1

        if solo, let fold, fold.intersects(full), !fold.isVerticalFold {
            arena = CGRect(x: 0, y: 0, width: size.width, height: max(0, fold.minY))
            let pad = CGRect(x: 0, y: fold.maxY, width: size.width, height: max(0, size.height - fold.maxY))
            console = pad
            let r = min(max(pad.height * 0.3, 44), 80)
            pads = [EscuadronPad(seat: humanSeats.first ?? 0,
                                 stick: CGPoint(x: pad.minX + 40 + r, y: pad.midY), stickRadius: r,
                                 fire: CGPoint(x: pad.maxX - 40 - r * 0.85, y: pad.midY), fireRadius: r * 0.85,
                                 rotation: 0)]
            return
        }

        let portrait = size.height >= size.width
        for seat in humanSeats {
            if solo || portrait {
                if seat == 0 || solo {
                    pads.append(EscuadronPad(seat: seat,
                                             stick: CGPoint(x: m + stickR, y: size.height - m - stickR), stickRadius: stickR,
                                             fire: CGPoint(x: size.width - m - fireR, y: size.height - m - fireR), fireRadius: fireR,
                                             rotation: 0))
                } else {
                    pads.append(EscuadronPad(seat: seat,
                                             stick: CGPoint(x: size.width - m - stickR, y: m + stickR), stickRadius: stickR,
                                             fire: CGPoint(x: m + fireR, y: m + fireR), fireRadius: fireR,
                                             rotation: .pi))
                }
            } else if seat == 0 {
                // Sentado a la izquierda del teléfono acostado.
                pads.append(EscuadronPad(seat: seat,
                                         stick: CGPoint(x: m + stickR, y: m + stickR), stickRadius: stickR,
                                         fire: CGPoint(x: m + fireR, y: size.height - m - fireR), fireRadius: fireR,
                                         rotation: .pi / 2))
            } else {
                pads.append(EscuadronPad(seat: seat,
                                         stick: CGPoint(x: size.width - m - stickR, y: size.height - m - stickR), stickRadius: stickR,
                                         fire: CGPoint(x: size.width - m - fireR, y: m + fireR), fireRadius: fireR,
                                         rotation: -.pi / 2))
            }
        }
    }
}

/// Reparte los dedos entre palancas y botones.
@MainActor
final class EscuadronInput {
    private(set) var knobs: [Int: CGVector] = [:]
    private(set) var firing: Set<Int> = []

    func update(_ touches: [TouchPoint], layout: EscuadronLayout, engine: EscuadronEngine) {
        var sticks: [Int: CGVector] = [:]
        var fire: Set<Int> = []
        for t in touches {
            for pad in layout.pads {
                let ds = hypot(t.began.x - pad.stick.x, t.began.y - pad.stick.y)
                let df = hypot(t.began.x - pad.fire.x, t.began.y - pad.fire.y)
                if df < pad.fireRadius * 1.6 && df < ds {
                    fire.insert(pad.seat)
                } else if ds < pad.stickRadius * 1.9 {
                    var v = CGVector(dx: (t.location.x - pad.stick.x) / pad.stickRadius, dy: (t.location.y - pad.stick.y) / pad.stickRadius)
                    let len = hypot(v.dx, v.dy)
                    if len > 1 { v.dx /= len; v.dy /= len }
                    sticks[pad.seat] = v
                }
            }
        }
        knobs = sticks
        firing = fire
        for seat in 0..<engine.inputs.count {
            engine.inputs[seat].stick = sticks[seat] ?? .zero
            engine.inputs[seat].fire = fire.contains(seat)
        }
    }

    func reset(engine: EscuadronEngine) {
        knobs = [:]
        firing = []
        for seat in 0..<engine.inputs.count { engine.inputs[seat] = .init() }
    }
}

struct EscuadronView: View {
    let session: GameSession
    @State private var engine: EscuadronEngine
    @State private var input = EscuadronInput()
    @State private var clock = SoloArcadeClock()

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: EscuadronEngine(players: session.players))
    }

    private var humanSeats: [Int] {
        session.players.indices.filter { session.players[$0].isHuman }
    }

    var body: some View {
        RetroFullBleed { proxy, insets in
            let layout = EscuadronLayout(size: proxy.size, fold: proxy.foldFrame, humanSeats: humanSeats, insets: insets)
            TimelineView(.animation(minimumInterval: nil, paused: !session.isRunning)) { timeline in
                ZStack {
                    Canvas { ctx, _ in
                        let renderer = EscuadronRenderer(engine: engine, layout: layout, input: input)
                        engine.setWorld(renderer.worldSize)
                        let dt = clock.delta(now: timeline.date, paused: !session.isRunning)
                        engine.step(dt: dt)
                        renderer.drawWorld(ctx)
                    }
                    .pixelated(3)
                    // Letreros y mandos en otra capa, sin pixelar, para que se lean nítidos.
                    Canvas { [date = timeline.date] ctx, _ in
                        _ = date
                        EscuadronRenderer(engine: engine, layout: layout, input: input).drawHUD(ctx)
                    }
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                MultiTouchSurface { touches in
                    input.update(touches, layout: layout, engine: engine)
                }
            }
        }
        .onAppear {
            engine.onFinish = { [session] winner, scores in
                guard !session.isAbandoned else { return }
                session.finish(winner: winner, scores: scores)
            }
        }
        .onChange(of: session.isPaused) { _, paused in
            if paused { input.reset(engine: engine) }
        }
        .accessibilityElement()
        .accessibilityLabel("Arena espacial con \(engine.aliveCount) naves")
    }
}
