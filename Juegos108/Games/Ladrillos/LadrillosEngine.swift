import SwiftUI

struct LadrillosBrick {
    var rect: CGRect
    var hits: Int
    let maxHits: Int
    let color: Color
    let points: Int
    var alive: Bool { hits > 0 }
}

struct LadrillosBall {
    var position: CGPoint
    var velocity: CGVector
    var trail: [CGPoint] = []
}

enum LadrillosPower: CaseIterable {
    case wide, slow, multi, life

    var letter: String {
        switch self {
        case .wide: "A"
        case .slow: "L"
        case .multi: "M"
        case .life: "+"
        }
    }

    var name: String {
        switch self {
        case .wide: "¡Paleta ancha!"
        case .slow: "Cámara lenta"
        case .multi: "¡Multibola!"
        case .life: "¡Vida extra!"
        }
    }

    var color: Color {
        switch self {
        case .wide: Color(hex: 0x38D6FF)
        case .slow: Color(hex: 0xB65CFF)
        case .multi: Color(hex: 0xFFD23F)
        case .life: Color(hex: 0xFF5CC8)
        }
    }
}

struct LadrillosDrop {
    var position: CGPoint
    let power: LadrillosPower
}

/// Motor de Ladrillos: paleta grande, pelota que rebota y muros de ladrillos por niveles.
/// Algunos ladrillos sueltan poderes (paleta ancha, cámara lenta, multibola, vida extra).
@MainActor
final class LadrillosEngine: SoloArcadeEngine {
    nonisolated static let width: CGFloat = 360
    nonisolated static let height: CGFloat = 540
    nonisolated static let columns = 8
    nonisolated static let brickHeight: CGFloat = 16
    nonisolated static let brickGap: CGFloat = 4
    nonisolated static let sideMargin: CGFloat = 12
    nonisolated static let topMargin: CGFloat = 64
    nonisolated static let paddleY: CGFloat = 498
    nonisolated static let paddleHeight: CGFloat = 12
    nonisolated static let ballRadius: CGFloat = 6.5
    nonisolated static let startLives = 3

    let fieldSize = CGSize(width: LadrillosEngine.width, height: LadrillosEngine.height)
    let aimsWithTouch = true
    let paddleColor: Color

    private(set) var bricks: [LadrillosBrick] = []
    private(set) var balls: [LadrillosBall] = []
    private(set) var drops: [LadrillosDrop] = []
    private(set) var paddleX: CGFloat = LadrillosEngine.width / 2
    /// La pelota espera sobre la paleta hasta que la lances.
    private(set) var ballOnPaddle = true
    private(set) var score = 0
    private(set) var lives = LadrillosEngine.startLives
    private(set) var level = 1
    private(set) var isOver = false

    private var rng: SoloArcadeRandom
    private var aimX: CGFloat?
    private var held: Set<SoloArcadeButton> = []
    private var wideUntil = 0.0
    private var slowUntil = 0.0
    private var time = 0.0
    private var banner: (text: String, until: Double)?
    private var particles: [(position: CGPoint, velocity: CGVector, born: Double, color: Color)] = []
    private var paddleFlash = 0.0
    private var levelClearAt: Double?

    init(paddleColor: Color = Color(hex: 0x38D6FF), seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        self.paddleColor = paddleColor
        rng = SoloArcadeRandom(seed: seed)
        buildLevel()
        banner = ("Nivel 1", 1.4)
    }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Vidas", value: "\(lives)", symbol: "heart.fill"),
            SoloArcadeHUDItem(title: "Nivel", value: "\(level)"),
        ]
    }

    var paddleWidth: CGFloat { time < wideUntil ? 118 : 80 }

    private var baseSpeed: CGFloat { min(300 + CGFloat(level - 1) * 18, 420) }
    private var maxSpeed: CGFloat { 560 }
    private var speedFactor: CGFloat { time < slowUntil ? 0.65 : 1 }

    // MARK: Niveles

    /// ¿Hay ladrillo en (columna, fila) para este patrón?
    static func pattern(_ index: Int, column c: Int, row r: Int) -> Bool {
        let cc = Double(c) - 3.5
        switch index % 6 {
        case 0: return r < 6
        case 1: return abs(cc) <= Double(r) * 0.6 + 0.5 && r < 7
        case 2: return (c + r).isMultiple(of: 2) && r < 8
        case 3: return abs(cc) + abs(Double(r) - 3.5) <= 4.5 && r < 8
        case 4: return r < 7 && (r.isMultiple(of: 2) || c % 3 != 1)
        default: return r < 8 && (c < 2 || c > 5 || r < 2 || r > 5)
        }
    }

    private func buildLevel() {
        let palette: [UInt32] = [0xFF4D5E, 0xFF8A3D, 0xFFD23F, 0xB6F04A, 0x3DDC84, 0x38D6FF, 0x4D8BFF, 0xB65CFF]
        let w = (Self.width - Self.sideMargin * 2 - Self.brickGap * CGFloat(Self.columns - 1)) / CGFloat(Self.columns)
        bricks = []
        for r in 0..<8 {
            for c in 0..<Self.columns where Self.pattern(level - 1, column: c, row: r) {
                let tough = level >= 3 && r < min(level - 2, 3)
                let hits = tough ? 2 : 1
                let rect = CGRect(
                    x: Self.sideMargin + CGFloat(c) * (w + Self.brickGap),
                    y: Self.topMargin + CGFloat(r) * (Self.brickHeight + Self.brickGap),
                    width: w, height: Self.brickHeight
                )
                bricks.append(LadrillosBrick(rect: rect, hits: hits, maxHits: hits, color: Color(hex: palette[r % palette.count]), points: (8 - r) * 5 + 10 * (hits - 1) + 10))
            }
        }
        resetBall()
    }

    private func resetBall() {
        drops = []
        ballOnPaddle = true
        balls = [LadrillosBall(position: CGPoint(x: paddleX, y: Self.paddleY - Self.ballRadius - 1), velocity: .zero)]
    }

    // MARK: Controles

    func press(_ button: SoloArcadeButton) {
        switch button {
        case .action, .up: launch()
        default: held.insert(button)
        }
    }

    func release(_ button: SoloArcadeButton) { held.remove(button) }

    func fieldTap() { launch() }

    func fieldAim(x: CGFloat, touching: Bool) {
        aimX = touching ? x * Self.width : nil
    }

    /// Movimiento relativo desde el trackpad (fracción de su ancho).
    func steer(by fraction: CGFloat) {
        aimX = nil
        paddleX = clampPaddle(paddleX + fraction * Self.width * 1.35)
    }

    func launch() {
        guard ballOnPaddle, !isOver, levelClearAt == nil else { return }
        ballOnPaddle = false
        let angle = CGFloat.random(in: -0.35...0.35, using: &rng)
        let speed = baseSpeed * speedFactor
        balls = balls.map { ball in
            var b = ball
            b.velocity = CGVector(dx: sin(angle) * speed, dy: -cos(angle) * speed)
            return b
        }
        Haptics.tap()
    }

    private func clampPaddle(_ x: CGFloat) -> CGFloat {
        let half = paddleWidth / 2
        return min(Self.width - half, max(half, x))
    }

    // MARK: Ciclo

    func update(dt: Double) {
        time += dt
        guard !isOver else { return }
        paddleFlash = max(0, paddleFlash - dt * 4)
        particles.removeAll { time - $0.born > 0.6 }

        if let levelClearAt {
            if time >= levelClearAt {
                self.levelClearAt = nil
                level += 1
                buildLevel()
                banner = ("Nivel \(level)", time + 1.4)
            }
            return
        }

        // Paleta
        if let aimX {
            paddleX += (aimX - paddleX) * min(1, CGFloat(dt) * 22)
        }
        if held.contains(.left) { paddleX -= 430 * CGFloat(dt) }
        if held.contains(.right) { paddleX += 430 * CGFloat(dt) }
        paddleX = clampPaddle(paddleX)

        if ballOnPaddle {
            for i in balls.indices {
                balls[i].position = CGPoint(x: paddleX, y: Self.paddleY - Self.ballRadius - 1)
            }
        } else {
            let steps = max(1, Int(ceil(dt / (1.0 / 240.0))))
            let h = CGFloat(dt) / CGFloat(steps)
            for _ in 0..<steps { physics(h) }
            for i in balls.indices {
                balls[i].trail.append(balls[i].position)
                if balls[i].trail.count > 8 { balls[i].trail.removeFirst() }
            }
        }

        updateDrops(CGFloat(dt))
    }

    private func physics(_ h: CGFloat) {
        let r = Self.ballRadius
        var lost: [Int] = []
        for i in balls.indices {
            var b = balls[i]
            // Ajustar la rapidez a cámara lenta / normal suavemente
            let speed = hypot(b.velocity.dx, b.velocity.dy)
            let wanted = min(max(speed, baseSpeed * 0.6), maxSpeed)
            let target = time < slowUntil ? min(wanted, baseSpeed * 0.65) : wanted
            if speed > 0, abs(target - speed) > 1 {
                let k = (speed + (target - speed) * 0.02) / speed
                b.velocity.dx *= k
                b.velocity.dy *= k
            }

            b.position.x += b.velocity.dx * h
            b.position.y += b.velocity.dy * h

            if b.position.x < r { b.position.x = r; b.velocity.dx = abs(b.velocity.dx) }
            if b.position.x > Self.width - r { b.position.x = Self.width - r; b.velocity.dx = -abs(b.velocity.dx) }
            if b.position.y < r { b.position.y = r; b.velocity.dy = abs(b.velocity.dy) }

            // Paleta
            let top = Self.paddleY
            let half = paddleWidth / 2
            if b.velocity.dy > 0,
               b.position.y + r >= top, b.position.y - r <= top + Self.paddleHeight,
               abs(b.position.x - paddleX) <= half + r {
                let rel = max(-1, min(1, (b.position.x - paddleX) / half))
                let angle = rel * (.pi * 0.36)
                let s = min(hypot(b.velocity.dx, b.velocity.dy) * 1.01, maxSpeed)
                b.velocity = CGVector(dx: sin(angle) * s, dy: -cos(angle) * s)
                b.position.y = top - r
                paddleFlash = 1
                Haptics.tap()
            }

            // Ladrillos (uno por sub-paso)
            for k in bricks.indices where bricks[k].alive {
                let rect = bricks[k].rect
                let cx = min(max(b.position.x, rect.minX), rect.maxX)
                let cy = min(max(b.position.y, rect.minY), rect.maxY)
                let dx = b.position.x - cx, dy = b.position.y - cy
                guard dx * dx + dy * dy <= r * r else { continue }
                let overlapX = rect.width / 2 + r - abs(b.position.x - rect.midX)
                let overlapY = rect.height / 2 + r - abs(b.position.y - rect.midY)
                if overlapX < overlapY {
                    let sign: CGFloat = b.position.x < rect.midX ? -1 : 1
                    b.velocity.dx = abs(b.velocity.dx) * sign
                    b.position.x += overlapX * sign
                } else {
                    let sign: CGFloat = b.position.y < rect.midY ? -1 : 1
                    b.velocity.dy = abs(b.velocity.dy) * sign
                    b.position.y += overlapY * sign
                }
                hit(k)
                let s = hypot(b.velocity.dx, b.velocity.dy)
                if s < maxSpeed {
                    let k2 = min(maxSpeed, s + 3) / s
                    b.velocity.dx *= k2
                    b.velocity.dy *= k2
                }
                break
            }

            // Evitar rebotes casi horizontales eternos
            let s = hypot(b.velocity.dx, b.velocity.dy)
            if s > 0, abs(b.velocity.dy) < s * 0.25 {
                b.velocity.dy = (b.velocity.dy < 0 ? -1 : 1) * s * 0.25
                b.velocity.dx = (b.velocity.dx < 0 ? -1 : 1) * s * sqrt(1 - 0.0625)
            }

            balls[i] = b
            if b.position.y - r > Self.height { lost.append(i) }
        }

        if !lost.isEmpty {
            for i in lost.reversed() { balls.remove(at: i) }
            if balls.isEmpty { loseLife() }
        }
    }

    private func hit(_ k: Int) {
        bricks[k].hits -= 1
        let brick = bricks[k]
        if brick.alive {
            Haptics.tap()
            return
        }
        score += brick.points * level
        Haptics.hit()
        let center = CGPoint(x: brick.rect.midX, y: brick.rect.midY)
        for _ in 0..<8 {
            let a = CGFloat.random(in: 0...(2 * .pi), using: &rng)
            let s = CGFloat.random(in: 40...150, using: &rng)
            particles.append((center, CGVector(dx: cos(a) * s, dy: sin(a) * s), time, brick.color))
        }
        if Double.random(in: 0...1, using: &rng) < 0.13 {
            let power = LadrillosPower.allCases.randomElement(using: &rng) ?? .wide
            drops.append(LadrillosDrop(position: center, power: power))
        }
        if !bricks.contains(where: \.alive) {
            levelClearAt = time + 1.6
            balls = balls.map { var b = $0; b.velocity = .zero; return b }
            banner = ("¡Muro destruido!", time + 1.6)
            Haptics.success()
        }
    }

    private func updateDrops(_ dt: CGFloat) {
        var kept: [LadrillosDrop] = []
        for var drop in drops {
            drop.position.y += 140 * dt
            let caught = abs(drop.position.x - paddleX) <= paddleWidth / 2 + 12
                && drop.position.y + 9 >= Self.paddleY && drop.position.y - 9 <= Self.paddleY + Self.paddleHeight
            if caught {
                apply(drop.power)
            } else if drop.position.y < Self.height + 20 {
                kept.append(drop)
            }
        }
        drops = kept
    }

    private func apply(_ power: LadrillosPower) {
        Haptics.success()
        banner = (power.name, time + 1.1)
        score += 25
        switch power {
        case .wide: wideUntil = time + 12
        case .slow: slowUntil = time + 9
        case .life: lives += 1
        case .multi:
            guard !ballOnPaddle else { return }
            var extra: [LadrillosBall] = []
            for b in balls.prefix(3) {
                for turn in [-0.45, 0.45] {
                    let c = CGFloat(cos(turn)), s = CGFloat(sin(turn))
                    let v = CGVector(dx: b.velocity.dx * c - b.velocity.dy * s, dy: b.velocity.dx * s + b.velocity.dy * c)
                    extra.append(LadrillosBall(position: b.position, velocity: v))
                }
            }
            balls += extra
        }
    }

    private func loseLife() {
        lives -= 1
        Haptics.thud()
        wideUntil = 0
        slowUntil = 0
        if lives <= 0 {
            isOver = true
            banner = ("Fin del juego", .infinity)
            Haptics.error()
        } else {
            banner = (lives == 1 ? "¡Última vida!" : "Te quedan \(lives) vidas", time + 1.3)
            resetBall()
        }
    }

    /// Solo para pruebas.
    func load(bricks: [LadrillosBrick], ball: LadrillosBall) {
        self.bricks = bricks
        self.balls = [ball]
        self.ballOnPaddle = false
        self.drops = []
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext) {
        let full = CGRect(origin: .zero, size: fieldSize)
        ctx.fill(
            Path(full),
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0x1A1046), Color(hex: 0x0A1C3A)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: full.maxY)
            )
        )
        // Rejilla de fondo
        var grid = Path()
        var gy: CGFloat = 0
        while gy < full.maxY {
            grid.move(to: CGPoint(x: 0, y: gy))
            grid.addLine(to: CGPoint(x: full.maxX, y: gy))
            gy += 30
        }
        var gx: CGFloat = 0
        while gx < full.maxX {
            grid.move(to: CGPoint(x: gx, y: 0))
            grid.addLine(to: CGPoint(x: gx, y: full.maxY))
            gx += 30
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.035)), lineWidth: 1)

        // Ladrillos
        for brick in bricks where brick.alive {
            let path = Path(roundedRect: brick.rect, cornerRadius: 4)
            ctx.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [brick.color, brick.color.opacity(0.65)]),
                    startPoint: CGPoint(x: brick.rect.minX, y: brick.rect.minY),
                    endPoint: CGPoint(x: brick.rect.minX, y: brick.rect.maxY)
                )
            )
            ctx.fill(Path(roundedRect: CGRect(x: brick.rect.minX + 3, y: brick.rect.minY + 2, width: brick.rect.width - 6, height: 4), cornerRadius: 2), with: .color(.white.opacity(0.35)))
            if brick.maxHits > 1 {
                let full = brick.hits == brick.maxHits
                ctx.stroke(path, with: .color(.white.opacity(full ? 0.85 : 0.35)), lineWidth: 2)
                if !full {
                    var crack = Path()
                    crack.move(to: CGPoint(x: brick.rect.midX - 6, y: brick.rect.minY + 2))
                    crack.addLine(to: CGPoint(x: brick.rect.midX, y: brick.rect.midY))
                    crack.addLine(to: CGPoint(x: brick.rect.midX - 3, y: brick.rect.maxY - 2))
                    ctx.stroke(crack, with: .color(.black.opacity(0.5)), lineWidth: 1.5)
                }
            }
        }

        // Partículas
        for p in particles {
            let age = time - p.born
            let pos = CGPoint(x: p.position.x + p.velocity.dx * CGFloat(age), y: p.position.y + p.velocity.dy * CGFloat(age) + 200 * CGFloat(age * age))
            let s: CGFloat = 4 * CGFloat(1 - age / 0.6)
            ctx.fill(Path(CGRect(x: pos.x - s / 2, y: pos.y - s / 2, width: s, height: s)), with: .color(p.color.opacity(1 - age / 0.6)))
        }

        // Poderes
        for drop in drops {
            let rect = CGRect(x: drop.position.x - 16, y: drop.position.y - 8, width: 32, height: 16)
            SoloArcadeDraw.glow(ctx, Path(roundedRect: rect, cornerRadius: 8), color: drop.power.color, radius: 8)
            ctx.draw(
                Text(drop.power.letter).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.black),
                at: drop.position
            )
        }

        // Paleta
        let paddle = CGRect(x: paddleX - paddleWidth / 2, y: Self.paddleY, width: paddleWidth, height: Self.paddleHeight)
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: paddleColor.opacity(0.6 + 0.4 * paddleFlash), radius: 10 + 10 * paddleFlash))
            layer.fill(
                Path(roundedRect: paddle, cornerRadius: Self.paddleHeight / 2),
                with: .linearGradient(Gradient(colors: [.white, paddleColor]), startPoint: CGPoint(x: paddle.minX, y: paddle.minY), endPoint: CGPoint(x: paddle.minX, y: paddle.maxY))
            )
        }

        // Pelotas
        let r = Self.ballRadius
        for ball in balls {
            for (k, p) in ball.trail.enumerated() {
                let a = Double(k + 1) / Double(ball.trail.count + 1)
                let rr = r * CGFloat(0.35 + 0.5 * a)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2)), with: .color(.white.opacity(0.3 * a)))
            }
            SoloArcadeDraw.glow(ctx, Path(ellipseIn: CGRect(x: ball.position.x - r, y: ball.position.y - r, width: r * 2, height: r * 2)), color: .white, radius: 9)
        }

        // Vidas (pelotitas abajo a la izquierda)
        for i in 0..<max(0, lives - 1) where i < 8 {
            ctx.fill(Path(ellipseIn: CGRect(x: 10 + CGFloat(i) * 14, y: Self.height - 18, width: 9, height: 9)), with: .color(paddleColor.opacity(0.8)))
        }

        if ballOnPaddle, !isOver, levelClearAt == nil, banner.map({ time >= $0.until }) ?? true {
            let pulse = 0.55 + 0.45 * sin(time * 4)
            ctx.draw(
                Text("Toca para lanzar").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(pulse)),
                at: CGPoint(x: Self.width / 2, y: Self.paddleY - 70)
            )
        }
        if let banner, time < banner.until {
            SoloArcadeDraw.banner(
                ctx, at: CGPoint(x: Self.width / 2, y: Self.height * 0.62),
                title: banner.text, size: 30,
                color: isOver ? Color(hex: 0xFF4D5E) : Theme.accent
            )
        }
    }
}
