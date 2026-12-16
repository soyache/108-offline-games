import SwiftUI

/// Física y dibujo de Ping Pong.
///
/// Coordenadas de cancha: `u` a lo largo del eje largo (0 = lado del jugador 0),
/// `v` a lo ancho. Así el mismo código sirve con la cancha vertical u horizontal.
@MainActor
final class PongEngine {
    nonisolated static let winningScore = 7

    let players: [Player]
    private(set) var scores = [0, 0]
    private(set) var isOver = false

    var onGameOver: ((Int, [Int]) -> Void)?
    /// Dedos actuales, en coordenadas de la vista.
    var touches: [TouchPoint] = []

    // Geometría (puntos)
    private var L: CGFloat = 0
    private var W: CGFloat = 0
    private var horizontal = false

    // Estado
    private var ball = CGPoint.zero // (u, v)
    private var vel = CGVector.zero
    private var paddle: [CGFloat] = [0, 0] // centro en v
    private var serveAt: Date?
    private var serveToward = 0
    private var lastTime: Date?
    private var hitGlow: [Double] = [0, 0]
    private var botError: [CGFloat] = [0, 0]
    private var trail: [CGPoint] = []
    private var rallyHits = 0

    init(players: [Player], firstServeToward: Int) {
        self.players = players
        self.serveToward = firstServeToward
    }

    // MARK: Medidas derivadas

    private var paddleLength: CGFloat { W * 0.24 }
    private var paddleThickness: CGFloat { max(12, L * 0.018) }
    private var paddleInset: CGFloat { max(24, L * 0.05) }
    private var ballRadius: CGFloat { max(8, W * 0.026) }
    private var baseSpeed: CGFloat { L * 0.6 }
    private var maxSpeed: CGFloat { L * 1.6 }

    private func faceU(_ i: Int) -> CGFloat {
        i == 0 ? paddleInset + paddleThickness : L - paddleInset - paddleThickness
    }

    // MARK: Conversión de coordenadas

    private func toScreen(_ p: CGPoint) -> CGPoint {
        horizontal ? CGPoint(x: p.x, y: p.y) : CGPoint(x: p.y, y: L - p.x)
    }

    private func toField(_ p: CGPoint) -> CGPoint {
        horizontal ? CGPoint(x: p.x, y: p.y) : CGPoint(x: L - p.y, y: p.x)
    }

    /// Rectángulo en pantalla para algo centrado en (u, v) con extensión (du, dv).
    private func screenRect(u: CGFloat, v: CGFloat, du: CGFloat, dv: CGFloat) -> CGRect {
        let c = toScreen(CGPoint(x: u, y: v))
        let size = horizontal ? CGSize(width: du, height: dv) : CGSize(width: dv, height: du)
        return CGRect(x: c.x - size.width / 2, y: c.y - size.height / 2, width: size.width, height: size.height)
    }

    // MARK: Simulación

    func step(now: Date, size: CGSize) {
        updateGeometry(size)
        guard L > 0, W > 0 else { return }
        if lastTime == nil {
            resetBall()
            serveAt = now.addingTimeInterval(1.4)
            paddle = [W / 2, W / 2]
        }
        let dt = CGFloat(min(max(now.timeIntervalSince(lastTime ?? now), 0), 1.0 / 30.0))
        lastTime = now
        guard !isOver else { return }

        movePaddles(dt)
        hitGlow = hitGlow.map { max(0, $0 - Double(dt) * 3) }

        if let serveAt {
            if now >= serveAt { launch() }
            return
        }

        ball.x += vel.dx * dt
        ball.y += vel.dy * dt
        trail.append(ball)
        if trail.count > 10 { trail.removeFirst() }

        let r = ballRadius
        if ball.y < r { ball.y = r; vel.dy = abs(vel.dy) }
        if ball.y > W - r { ball.y = W - r; vel.dy = -abs(vel.dy) }

        checkPaddle(0)
        checkPaddle(1)

        if ball.x < -r * 2 { point(for: 1, now: now) }
        else if ball.x > L + r * 2 { point(for: 0, now: now) }
    }

    private func updateGeometry(_ size: CGSize) {
        let newHorizontal = size.width > size.height
        let newL = max(size.width, size.height)
        let newW = min(size.width, size.height)
        guard newL != L || newW != W || newHorizontal != horizontal else { return }
        if L > 0, W > 0 {
            // Reescalar al doblar/girar el teléfono.
            let su = newL / L, sv = newW / W
            ball = CGPoint(x: ball.x * su, y: ball.y * sv)
            vel = CGVector(dx: vel.dx * su, dy: vel.dy * sv)
            paddle = paddle.map { $0 * sv }
            trail.removeAll()
        }
        L = newL; W = newW; horizontal = newHorizontal
    }

    private func resetBall() {
        ball = CGPoint(x: L / 2, y: W / 2)
        vel = .zero
        trail.removeAll()
        rallyHits = 0
    }

    private func launch() {
        serveAt = nil
        let angle = CGFloat.random(in: -0.45...0.45)
        let dir: CGFloat = serveToward == 0 ? -1 : 1
        vel = CGVector(dx: cos(angle) * baseSpeed * dir, dy: sin(angle) * baseSpeed)
        refreshBotErrors()
    }

    private func checkPaddle(_ i: Int) {
        let r = ballRadius
        let face = faceU(i)
        let approaching = i == 0 ? vel.dx < 0 : vel.dx > 0
        guard approaching else { return }
        let edge = i == 0 ? ball.x - r : ball.x + r
        let crossed = i == 0
            ? (edge <= face && edge >= face - paddleThickness - r)
            : (edge >= face && edge <= face + paddleThickness + r)
        guard crossed, abs(ball.y - paddle[i]) <= paddleLength / 2 + r else { return }

        let rel = max(-1, min(1, (ball.y - paddle[i]) / (paddleLength / 2)))
        let angle = rel * (.pi / 3) // hasta 60°
        rallyHits += 1
        let speed = min(maxSpeed, hypot(vel.dx, vel.dy) * 1.06)
        let dir: CGFloat = i == 0 ? 1 : -1
        vel = CGVector(dx: cos(angle) * speed * dir, dy: sin(angle) * speed)
        ball.x = i == 0 ? face + r : face - r
        hitGlow[i] = 1
        refreshBotErrors()
        Haptics.hit()
    }

    private func point(for scorer: Int, now: Date) {
        scores[scorer] += 1
        Haptics.thud()
        if scores[scorer] >= Self.winningScore {
            isOver = true
            let final = scores
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                self?.onGameOver?(scorer, final)
            }
            return
        }
        serveToward = 1 - scorer
        resetBall()
        serveAt = now.addingTimeInterval(1.0)
    }

    // MARK: Control

    private func movePaddles(_ dt: CGFloat) {
        var humanTarget: [CGFloat?] = [nil, nil]
        for t in touches {
            let f = toField(t.location)
            let side = f.x < L / 2 ? 0 : 1
            humanTarget[side] = f.y
        }
        let half = paddleLength / 2
        for i in 0..<2 {
            if let difficulty = players[i].botDifficulty {
                let target = botTarget(i, difficulty)
                let maxMove = botSpeed(difficulty) * W * dt
                paddle[i] += max(-maxMove, min(maxMove, target - paddle[i]))
            } else if let target = humanTarget[i] {
                paddle[i] += (target - paddle[i]) * min(1, dt * 28)
            }
            paddle[i] = max(half, min(W - half, paddle[i]))
        }
    }

    private func botSpeed(_ d: BotDifficulty) -> CGFloat {
        switch d {
        case .easy: 0.55
        case .medium: 1.0
        case .hard: 1.9
        }
    }

    private func refreshBotErrors() {
        for i in 0..<2 {
            guard let d = players[i].botDifficulty else { continue }
            let spread: CGFloat = switch d {
            case .easy: 0.75
            case .medium: 0.45
            case .hard: 0.2
            }
            botError[i] = CGFloat.random(in: -spread...spread) * paddleLength / 2 * 1.4
        }
    }

    private func botTarget(_ i: Int, _ d: BotDifficulty) -> CGFloat {
        let approaching = i == 0 ? vel.dx < 0 : vel.dx > 0
        guard serveAt == nil, approaching else { return W / 2 }
        switch d {
        case .easy:
            return ball.y + botError[i]
        case .medium, .hard:
            let distance = abs(faceU(i) - ball.x)
            let t = distance / max(abs(vel.dx), 1)
            return reflect(ball.y + vel.dy * t) + botError[i]
        }
    }

    /// Posición en v tras rebotar en las paredes.
    private func reflect(_ v: CGFloat) -> CGFloat {
        let r = ballRadius
        let range = W - 2 * r
        guard range > 0 else { return W / 2 }
        var m = (v - r).truncatingRemainder(dividingBy: 2 * range)
        if m < 0 { m += 2 * range }
        if m > range { m = 2 * range - m }
        return m + r
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        guard L > 0 else { return }
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(
            Path(roundedRect: full, cornerRadius: 24),
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0x06303A), Color(hex: 0x0B1D3A)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)
            )
        )

        // Zonas de cada jugador
        for i in 0..<2 {
            let u = i == 0 ? L * 0.125 : L * 0.875
            let zone = screenRect(u: u, v: W / 2, du: L * 0.25, dv: W)
            ctx.fill(Path(zone), with: .color(players[i].color.opacity(0.06)))
        }

        // Bordes y red
        ctx.stroke(Path(roundedRect: full.insetBy(dx: 2, dy: 2), cornerRadius: 22), with: .color(.white.opacity(0.18)), lineWidth: 3)
        var net = Path()
        net.move(to: toScreen(CGPoint(x: L / 2, y: 0)))
        net.addLine(to: toScreen(CGPoint(x: L / 2, y: W)))
        ctx.stroke(net, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [10, 14]))

        // Marcadores
        for i in 0..<2 {
            let u = i == 0 ? L * 0.3 : L * 0.7
            var c = ctx
            let p = toScreen(CGPoint(x: u, y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: scoreRotation(i))
            c.draw(
                Text("\(scores[i])")
                    .font(.system(size: min(W * 0.28, 140), weight: .heavy, design: .rounded))
                    .foregroundStyle(players[i].color.opacity(0.35)),
                at: .zero
            )
            c.draw(
                Text(players[i].name)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45)),
                at: CGPoint(x: 0, y: min(W * 0.28, 140) * 0.62)
            )
        }

        // Paletas
        for i in 0..<2 {
            let u = i == 0 ? paddleInset + paddleThickness / 2 : L - paddleInset - paddleThickness / 2
            let rect = screenRect(u: u, v: paddle[i], du: paddleThickness, dv: paddleLength)
            let path = Path(roundedRect: rect, cornerRadius: paddleThickness / 2)
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: players[i].color.opacity(0.6 + 0.4 * hitGlow[i]), radius: 10 + 16 * hitGlow[i]))
                layer.fill(path, with: .color(players[i].color))
            }
        }

        // Pelota con estela
        let r = ballRadius
        for (k, p) in trail.enumerated() {
            let alpha = Double(k + 1) / Double(trail.count + 1) * 0.35
            let s = toScreen(p)
            let rr = r * CGFloat(0.4 + 0.6 * Double(k + 1) / Double(trail.count + 1))
            ctx.fill(Path(ellipseIn: CGRect(x: s.x - rr, y: s.y - rr, width: rr * 2, height: rr * 2)), with: .color(.white.opacity(alpha)))
        }
        let b = toScreen(ball)
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: .white.opacity(0.8), radius: 12))
            layer.fill(Path(ellipseIn: CGRect(x: b.x - r, y: b.y - r, width: r * 2, height: r * 2)), with: .color(.white))
        }

        if serveAt != nil, !isOver {
            let receiver = players[serveToward]
            var c = ctx
            let p = toScreen(CGPoint(x: L / 2, y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: scoreRotation(serveToward))
            c.draw(
                Text("Saque hacia \(receiver.name)")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8)),
                at: CGPoint(x: 0, y: horizontal ? 0 : 34)
            )
        }
    }

    /// Texto orientado hacia cada jugador.
    private func scoreRotation(_ i: Int) -> Angle {
        if horizontal { return .degrees(i == 0 ? 90 : -90) }
        return .degrees(i == 0 ? 0 : 180)
    }
}
