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
    private(set) var paddle: [CGFloat] = [0, 0] // centro en v
    private var serveAt: Date?
    private var serveToward = 0
    private var lastTime: Date?
    private var hitGlow: [Double] = [0, 0]
    private var botError: [CGFloat] = [0, 0]
    private var trail: [CGPoint] = []
    private var rallyHits = 0
    /// Chispas de golpes y puntos, en coordenadas de pantalla.
    private let fx = Chispas()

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
        // Tras una pausa, el saque espera lo que le faltaba.
        if let lastTime, now.timeIntervalSince(lastTime) > 0.25 {
            serveAt = serveAt?.addingTimeInterval(now.timeIntervalSince(lastTime))
        }
        let dt = CGFloat(min(max(now.timeIntervalSince(lastTime ?? now), 0), 1.0 / 30.0))
        lastTime = now
        fx.avanza(Double(dt))
        guard !isOver else { return }

        movePaddles(dt)
        hitGlow = hitGlow.map { max(0, $0 - Double(dt) * 3) }

        if let serveAt {
            if now >= serveAt { launch() }
            return
        }

        let r = ballRadius
        // Subpasos de menos de una pelota: ni a toda velocidad atraviesa la paleta.
        let steps = max(1, Int((hypot(vel.dx, vel.dy) * dt / r).rounded(.up)))
        for _ in 0..<steps {
            ball.x += vel.dx * dt / CGFloat(steps)
            ball.y += vel.dy * dt / CGFloat(steps)
            if ball.y < r { ball.y = r; vel.dy = abs(vel.dy); wallHit() }
            if ball.y > W - r { ball.y = W - r; vel.dy = -abs(vel.dy); wallHit() }
            checkPaddle(0)
            checkPaddle(1)
        }
        trail.append(ball)
        if trail.count > 10 { trail.removeFirst() }

        if ball.x < -r * 2 { point(for: 1, now: now) }
        else if ball.x > L + r * 2 { point(for: 0, now: now) }
    }

    private func wallHit() {
        Sonido.play(.pared)
        fx.estallido(en: toScreen(ball), color: Arcade.blue, cantidad: 5, velocidad: 90)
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
        // Cada golpe del peloteo suena más agudo: se siente la tensión.
        Sonido.play(.rebote, notas: min(12, rallyHits - 1))
        fx.estallido(en: toScreen(CGPoint(x: face, y: ball.y)), color: players[i].color, cantidad: min(22, 8 + rallyHits), velocidad: 190)
        if rallyHits >= 8 { Impacto.golpe(.leve) }
    }

    private func point(for scorer: Int, now: Date) {
        scores[scorer] += 1
        Haptics.thud()
        let goal = toScreen(CGPoint(x: scorer == 0 ? L : 0, y: min(W, max(0, ball.y))))
        fx.estallido(en: goal, color: players[scorer].color, cantidad: 44, velocidad: 380, lado: 7, vida: 0.8)
        fx.onda(en: goal, color: players[scorer].color, radio: 90)
        Impacto.golpe(.fuerte, color: players[scorer].color)
        Sonido.play(.gol)
        if scores[scorer] >= Self.winningScore {
            isOver = true
            onGameOver?(scorer, scores)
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
            // El dedo es de quien empezó a tocar en su mitad, aunque después cruce la red.
            let side = toField(t.began).x < L / 2 ? 0 : 1
            humanTarget[side] = toField(t.location).y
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

    /// Cancha, paletas y pelota (va pixelado).
    func draw(_ ctx: GraphicsContext, size: CGSize) {
        guard L > 0 else { return }
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(Path(full), with: .color(.black))
        ctx.stroke(Path(full.insetBy(dx: 3, dy: 3)), with: .color(Arcade.blue), lineWidth: 6)

        // Red de cuadros
        let dash: CGFloat = 12
        let count = max(1, Int(W / (dash * 2)))
        for k in 0..<count {
            let v = (CGFloat(k) + 0.5) * W / CGFloat(count)
            ctx.fill(Path(screenRect(u: L / 2, v: v, du: 6, dv: dash)), with: .color(.white.opacity(0.8)))
        }

        for i in 0..<2 {
            let u = i == 0 ? paddleInset + paddleThickness / 2 : L - paddleInset - paddleThickness / 2
            let rect = screenRect(u: u, v: paddle[i], du: paddleThickness, dv: paddleLength)
            ctx.fill(Path(rect), with: .color(hitGlow[i] > 0.4 ? .white : players[i].color))
        }

        // Pelota cuadrada; la estela son copias más chicas.
        let r = ballRadius
        for (k, p) in trail.enumerated() where k % 2 == 0 {
            let s = toScreen(p)
            let rr = r * CGFloat(0.2 + 0.5 * Double(k + 1) / Double(trail.count + 1))
            ctx.fill(Path(CGRect(x: s.x - rr, y: s.y - rr, width: rr * 2, height: rr * 2)), with: .color(Arcade.orange))
        }
        let b = toScreen(ball)
        ctx.fill(Path(CGRect(x: b.x - r, y: b.y - r, width: r * 2, height: r * 2)), with: .color(Arcade.yellow))
        fx.dibuja(ctx)
    }

    /// Marcadores y avisos (van nítidos, en la capa de encima).
    func drawText(_ ctx: GraphicsContext, size: CGSize) {
        guard L > 0 else { return }
        let big = min(W * 0.28, 130)
        for i in 0..<2 {
            var c = ctx
            let p = toScreen(CGPoint(x: i == 0 ? L * 0.3 : L * 0.7, y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: scoreRotation(i))
            c.arcadeText("\(scores[i])", size: big, color: players[i].color.opacity(0.45), at: .zero)
            c.arcadeText(players[i].name, size: 17, color: .white.opacity(0.6), at: CGPoint(x: 0, y: big * 0.68))
        }
        if serveAt != nil, !isOver {
            var c = ctx
            let p = toScreen(CGPoint(x: L / 2, y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: scoreRotation(serveToward))
            c.arcadeText("Saque hacia \(players[serveToward].name)", size: 17, color: Arcade.yellow, at: CGPoint(x: 0, y: 44))
        }
    }

    /// Solo para pruebas: pelota en juego a esta distancia del fondo del jugador 0, directa a su paleta.
    func loadBall(distance: CGFloat, speed: CGFloat) {
        serveAt = nil
        ball = CGPoint(x: distance, y: paddle[0])
        vel = CGVector(dx: -speed, dy: 0)
    }

    /// Texto orientado hacia cada jugador.
    private func scoreRotation(_ i: Int) -> Angle {
        if horizontal { return .degrees(i == 0 ? 90 : -90) }
        return .degrees(i == 0 ? 0 : 180)
    }
}
