import SwiftUI

/// Un dardo clavado en la diana.
struct PlacedDart: Identifiable, Equatable {
    let id = UUID()
    let position: CGPoint // normalizado
    let player: Int
    let hit: DartsBoard.Hit
}

/// Estado de una ronda de Dardos 301.
@MainActor
@Observable
final class DartsGame {
    nonisolated static let startScore = 301
    nonisolated static let maxRounds = 10
    static let dartsPerTurn = 3
    /// Amplitud del pulso (en radios normalizados) y dispersión del tiro humano.
    static let sway: CGFloat = 0.03
    static let humanSpread: CGFloat = 0.012

    let session: GameSession
    private(set) var remaining: [Int]
    private(set) var current: Int
    private(set) var round = 1
    private(set) var turnDarts: [PlacedDart] = []
    private(set) var message = ""
    private(set) var busy = false
    private(set) var isOver = false
    /// Mira del bot (para animarla); la del humano la maneja la vista.
    private(set) var botAim: CGPoint?
    private var turnStart: Int
    private let firstPlayer: Int

    init(session: GameSession) {
        self.session = session
        self.remaining = Array(repeating: Self.startScore, count: session.players.count)
        self.current = session.startingPlayerIndex
        self.firstPlayer = session.startingPlayerIndex
        self.turnStart = Self.startScore
    }

    var currentPlayer: Player { session.players[current] }
    var canHumanThrow: Bool { !busy && !isOver && currentPlayer.isHuman }
    var dartNumber: Int { turnDarts.count + 1 }

    func start() {
        message = "Turno de \(currentPlayer.name)"
        runBotIfNeeded()
    }

    /// Movimiento de la mira humana en el tiempo `t`.
    static func swayOffset(at t: TimeInterval) -> CGPoint {
        CGPoint(
            x: sway * CGFloat(sin(t * 1.7) * 0.7 + sin(t * 4.1) * 0.3),
            y: sway * CGFloat(cos(t * 1.3) * 0.7 + sin(t * 3.7) * 0.3)
        )
    }

    func humanThrow(at aim: CGPoint) {
        guard canHumanThrow else { return }
        land(DartsAI.scatter(aim, sigma: Self.humanSpread))
    }

    private func land(_ point: CGPoint) {
        let hit = DartsBoard.score(at: point)
        turnDarts.append(PlacedDart(position: point, player: current, hit: hit))
        if hit.points == 0 { Haptics.tap() } else if hit.multiplier >= 2 { Haptics.thud() } else { Haptics.hit() }

        let after = remaining[current] - hit.points
        if after < 0 {
            remaining[current] = turnStart
            message = "¡Te pasaste! \(hit.label) no cuenta"
            Haptics.error()
            endTurn()
        } else if after == 0 {
            remaining[current] = 0
            message = "¡\(hit.label) y cierra en cero!"
            isOver = true
            let winner = current
            let scores = remaining
            Task {
                try? await Task.sleep(for: .milliseconds(1200))
                session.finish(winner: winner, scores: scores)
            }
        } else {
            remaining[current] = after
            message = turnDarts.map(\.hit.label).joined(separator: " · ")
            if turnDarts.count >= Self.dartsPerTurn {
                endTurn()
            } else {
                runBotIfNeeded()
            }
        }
    }

    private func endTurn() {
        busy = true
        Task {
            try? await Task.sleep(for: .milliseconds(1400))
            guard !isOver else { return }
            turnDarts.removeAll()
            let next = (current + 1) % session.players.count
            if next == firstPlayer {
                if round >= Self.maxRounds {
                    finishByRounds()
                    return
                }
                round += 1
            }
            current = next
            turnStart = remaining[current]
            message = "Turno de \(currentPlayer.name)"
            busy = false
            runBotIfNeeded()
        }
    }

    private func finishByRounds() {
        isOver = true
        let scores = remaining
        message = "Se acabaron las rondas"
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            if scores[0] == scores[1] {
                session.finishDraw(scores: scores)
            } else {
                session.finish(winner: scores[0] < scores[1] ? 0 : 1, scores: scores)
            }
        }
    }

    private func runBotIfNeeded() {
        guard !isOver, let difficulty = currentPlayer.botDifficulty else { return }
        busy = true
        let me = current
        let dartIndex = turnDarts.count
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !isOver, current == me, turnDarts.count == dartIndex else { return }
            let target = DartsAI.target(remaining: remaining[me], difficulty: difficulty)
            withAnimation(.easeInOut(duration: 0.55)) { botAim = target }
            try? await Task.sleep(for: .milliseconds(700))
            guard !isOver, current == me else { return }
            botAim = nil
            busy = false
            // `land` vuelve a llamar a runBotIfNeeded para el siguiente dardo.
            withAnimation(.spring(duration: 0.25)) {
                land(DartsAI.scatter(target, sigma: DartsAI.spread(difficulty)))
            }
        }
    }
}

struct DartsView: View {
    let session: GameSession
    @State private var game: DartsGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: DartsGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            DartboardView(game: game)
                .padding(12)
        } secondary: {
            DuelHUD(
                session: session,
                activeIndex: game.isOver ? nil : game.current,
                detail: { "\(game.remaining[$0])" },
                caption: { i in
                    i == game.current && !game.isOver
                        ? "Ronda \(game.round)/\(DartsGame.maxRounds) · dardo \(min(game.dartNumber, DartsGame.dartsPerTurn))/\(DartsGame.dartsPerTurn)"
                        : "Ronda \(game.round)/\(DartsGame.maxRounds)"
                },
                message: game.message
            )
            .padding(.top, 44)
        }
        .onAppear { game.start() }
    }
}

/// Diana dibujada + mira + dardos.
struct DartboardView: View {
    let game: DartsGame
    @State private var fingerAim: CGPoint? // normalizado, sin pulso
    @State private var aimStart = Date()

    /// La mira aparece por encima del dedo para que no lo tape.
    private let fingerOffset: CGFloat = 70

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let radius = side / 2 / 1.3
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)

            ZStack {
                Canvas { ctx, _ in
                    DartboardRenderer.draw(ctx, center: center, radius: radius)
                }

                ForEach(game.turnDarts) { dart in
                    DartMarker(color: game.session.players[dart.player].color, label: dart.hit.label)
                        .position(screen(dart.position, center, radius))
                        .transition(.scale(scale: 2.5).combined(with: .opacity))
                }

                if let botAim = game.botAim {
                    Reticle(color: game.currentPlayer.color)
                        .position(screen(botAim, center, radius))
                }

                if fingerAim != nil {
                    TimelineView(.animation) { timeline in
                        let p = currentAim(at: timeline.date) ?? .zero
                        Reticle(color: game.currentPlayer.color)
                            .position(screen(p, center, radius))
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard game.canHumanThrow else { return }
                        if fingerAim == nil {
                            aimStart = .now
                            Haptics.selection()
                        }
                        let raised = CGPoint(x: value.location.x, y: value.location.y - fingerOffset)
                        fingerAim = normalized(raised, center, radius)
                    }
                    .onEnded { _ in
                        defer { fingerAim = nil }
                        guard game.canHumanThrow, let aim = currentAim(at: .now) else { return }
                        withAnimation(.spring(duration: 0.25)) {
                            game.humanThrow(at: aim)
                        }
                    }
            )
            .animation(.spring(duration: 0.25), value: game.turnDarts)
        }
        .accessibilityElement()
        .accessibilityLabel("Diana. Mantén el dedo para apuntar y suelta para lanzar.")
    }

    private func currentAim(at date: Date) -> CGPoint? {
        guard let fingerAim else { return nil }
        let sway = DartsGame.swayOffset(at: date.timeIntervalSince(aimStart))
        return CGPoint(x: fingerAim.x + sway.x, y: fingerAim.y + sway.y)
    }

    private func screen(_ p: CGPoint, _ c: CGPoint, _ r: CGFloat) -> CGPoint {
        CGPoint(x: c.x + p.x * r, y: c.y + p.y * r)
    }

    private func normalized(_ p: CGPoint, _ c: CGPoint, _ r: CGFloat) -> CGPoint {
        CGPoint(x: (p.x - c.x) / r, y: (p.y - c.y) / r)
    }
}

struct Reticle: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle().strokeBorder(.white, lineWidth: 2)
            Circle().strokeBorder(color, lineWidth: 1).padding(3)
            Rectangle().fill(.white).frame(width: 1.5, height: 30)
            Rectangle().fill(.white).frame(width: 30, height: 1.5)
        }
        .frame(width: 30, height: 30)
        .shadow(color: .black.opacity(0.6), radius: 3)
        .allowsHitTesting(false)
    }
}

struct DartMarker: View {
    let color: Color
    let label: String

    var body: some View {
        ZStack {
            Circle()
                .fill(color)
                .frame(width: 14, height: 14)
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
            Text(label)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(color.opacity(0.9), in: Capsule())
                .offset(y: -17)
        }
        .allowsHitTesting(false)
    }
}

/// Dibuja la diana clásica (negro/crema, rojo/verde).
enum DartboardRenderer {
    static let black = Color(hex: 0x1B1B1B)
    static let cream = Color(hex: 0xF1E3C6)
    static let red = Color(hex: 0xD3302F)
    static let green = Color(hex: 0x1C8A4B)

    static func draw(_ ctx: GraphicsContext, center c: CGPoint, radius R: CGFloat) {
        func pt(_ deg: Double, _ r: CGFloat) -> CGPoint {
            let p = DartsBoard.polar(deg, r * R)
            return CGPoint(x: c.x + p.x, y: c.y + p.y)
        }
        func circle(_ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: c.x - r * R, y: c.y - r * R, width: 2 * r * R, height: 2 * r * R))
        }
        func sector(_ index: Int, _ r0: CGFloat, _ r1: CGFloat) -> Path {
            let a0 = Double(index) * 18 - 9
            var p = Path()
            let steps = 8
            for s in 0...steps {
                let a = a0 + 18 * Double(s) / Double(steps)
                if s == 0 { p.move(to: pt(a, r1)) } else { p.addLine(to: pt(a, r1)) }
            }
            for s in stride(from: steps, through: 0, by: -1) {
                p.addLine(to: pt(a0 + 18 * Double(s) / Double(steps), r0))
            }
            p.closeSubpath()
            return p
        }

        // Marco exterior con sombra
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.6), radius: R * 0.08, y: R * 0.03))
            layer.fill(circle(1.28), with: .color(Color(hex: 0x111111)))
        }
        ctx.stroke(circle(1.28), with: .color(Color(hex: 0x3A3A3A)), lineWidth: max(2, R * 0.015))

        for i in 0..<20 {
            let even = i % 2 == 0
            let single = even ? black : cream
            let multi = even ? red : green
            ctx.fill(sector(i, DartsBoard.doubleInner, 1), with: .color(multi))
            ctx.fill(sector(i, DartsBoard.tripleOuter, DartsBoard.doubleInner), with: .color(single))
            ctx.fill(sector(i, DartsBoard.tripleInner, DartsBoard.tripleOuter), with: .color(multi))
            ctx.fill(sector(i, DartsBoard.outerBullRadius, DartsBoard.tripleInner), with: .color(single))
        }
        ctx.fill(circle(DartsBoard.outerBullRadius), with: .color(green))
        ctx.fill(circle(DartsBoard.bullRadius), with: .color(red))

        // Alambres
        let wire = GraphicsContext.Shading.color(Color(hex: 0xC9C9C9).opacity(0.7))
        let wireWidth = max(0.8, R * 0.006)
        for r in [1, DartsBoard.doubleInner, DartsBoard.tripleOuter, DartsBoard.tripleInner, DartsBoard.outerBullRadius, DartsBoard.bullRadius] {
            ctx.stroke(circle(r), with: wire, lineWidth: wireWidth)
        }
        var spokes = Path()
        for i in 0..<20 {
            let a = Double(i) * 18 - 9
            spokes.move(to: pt(a, DartsBoard.outerBullRadius))
            spokes.addLine(to: pt(a, 1))
        }
        ctx.stroke(spokes, with: wire, lineWidth: wireWidth)

        // Números
        for (i, n) in DartsBoard.numbers.enumerated() {
            ctx.draw(
                Text("\(n)")
                    .font(.system(size: R * 0.13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white),
                at: pt(Double(i) * 18, 1.14)
            )
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: DartsModule.definition, players: players, store: nil))
}
