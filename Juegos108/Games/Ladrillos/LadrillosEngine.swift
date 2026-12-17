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
        case .wide: Arcade.cyan
        case .slow: Arcade.magenta
        case .multi: Arcade.yellow
        case .life: Arcade.green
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

    let fx = Chispas()
    /// Ladrillos rotos sin tocar la paleta: suben el tono.
    private var chain = 0
    private var rng: SoloArcadeRandom
    private var aimX: CGFloat?
    private var held: Set<SoloArcadeButton> = []
    private var wideUntil = 0.0
    private var slowUntil = 0.0
    private var time = 0.0
    private var banner: (text: String, until: Double)?
    private var paddleFlash = 0.0
    private var levelClearAt: Double?

    init(paddleColor: Color = Arcade.cyan, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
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
        let palette: [UInt32] = [0xFF2E4D, 0xFF9D00, 0xFFE100, 0x00C853, 0x22E0FF, 0x2038FF, 0xFF3DD8, 0xFFFFFF]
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

    func padDrag(by fraction: CGFloat) { steer(by: fraction) }
    func padTap(x: CGFloat) { launch() }

    /// Movimiento relativo desde el área de deslizar (fracción del ancho de la cancha).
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
        Sonido.play(.salto)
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
            // Al acabar la cámara lenta vuelve, por lo menos, a la rapidez del nivel.
            let target = time < slowUntil ? baseSpeed * 0.65 : min(max(speed, baseSpeed), maxSpeed)
            if speed > 0, abs(target - speed) > 1 {
                let k = (speed + (target - speed) * 0.02) / speed
                b.velocity.dx *= k
                b.velocity.dy *= k
            }

            b.position.x += b.velocity.dx * h
            b.position.y += b.velocity.dy * h

            if b.position.x < r { b.position.x = r; b.velocity.dx = abs(b.velocity.dx); Sonido.play(.pared, volumen: 0.6) }
            if b.position.x > Self.width - r { b.position.x = Self.width - r; b.velocity.dx = -abs(b.velocity.dx); Sonido.play(.pared, volumen: 0.6) }
            if b.position.y < r { b.position.y = r; b.velocity.dy = abs(b.velocity.dy); Sonido.play(.pared, volumen: 0.6) }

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
                chain = 0
                Haptics.tap()
                Sonido.play(.rebote)
                fx.estallido(en: CGPoint(x: b.position.x, y: top), color: paddleColor, cantidad: 6, velocidad: 110, direccion: -.pi / 2, apertura: .pi * 0.8)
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
            Sonido.play(.impacto, notas: 5, volumen: 0.7)
            fx.estallido(en: CGPoint(x: brick.rect.midX, y: brick.rect.midY), color: .white, cantidad: 4, velocidad: 90)
            return
        }
        score += brick.points * level
        Haptics.hit()
        let center = CGPoint(x: brick.rect.midX, y: brick.rect.midY)
        Sonido.play(.ficha, notas: min(19, 5 + chain * 2))
        chain += 1
        fx.estallido(en: center, color: brick.color, cantidad: 12, velocidad: 190, vida: 0.65, gravedad: 360)
        if chain.isMultiple(of: 6) { Impacto.golpe(.leve) }
        if Double.random(in: 0...1, using: &rng) < 0.13 {
            let power = LadrillosPower.allCases.randomElement(using: &rng) ?? .wide
            drops.append(LadrillosDrop(position: center, power: power))
        }
        if !bricks.contains(where: \.alive) {
            levelClearAt = time + 1.6
            balls = balls.map { var b = $0; b.velocity = .zero; return b }
            banner = ("¡Muro destruido!", time + 1.6)
            Haptics.success()
            Sonido.play(.nivel)
            Impacto.golpe(.medio, color: Arcade.green)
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

    func apply(_ power: LadrillosPower) {
        Haptics.success()
        Sonido.play(.poder)
        fx.estallido(en: CGPoint(x: paddleX, y: Self.paddleY), color: power.color, cantidad: 20, velocidad: 200, direccion: -.pi / 2, apertura: .pi)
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
        Sonido.play(lives <= 0 ? .derrota : .choque)
        Impacto.golpe(.fuerte, color: Arcade.red)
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
        ctx.fill(Path(full), with: .color(.black))

        // Ladrillos
        for brick in bricks where brick.alive {
            let path = Path(brick.rect)
            ctx.fill(path, with: .color(brick.color))
            ctx.fill(Path(CGRect(x: brick.rect.minX, y: brick.rect.maxY - 4, width: brick.rect.width, height: 4)), with: .color(.black.opacity(0.4)))
            if brick.maxHits > 1 {
                let full = brick.hits == brick.maxHits
                ctx.stroke(path, with: .color(full ? .white : Arcade.gray), lineWidth: 3)
                if !full {
                    var crack = Path()
                    crack.move(to: CGPoint(x: brick.rect.midX - 6, y: brick.rect.minY + 2))
                    crack.addLine(to: CGPoint(x: brick.rect.midX, y: brick.rect.midY))
                    crack.addLine(to: CGPoint(x: brick.rect.midX - 3, y: brick.rect.maxY - 2))
                    ctx.stroke(crack, with: .color(.black), lineWidth: 3)
                }
            }
        }

        // Poderes
        for drop in drops {
            let rect = CGRect(x: drop.position.x - 16, y: drop.position.y - 8, width: 32, height: 16)
            ctx.fill(Path(rect), with: .color(drop.power.color))
        }

        // Paleta
        let paddle = CGRect(x: paddleX - paddleWidth / 2, y: Self.paddleY, width: paddleWidth, height: Self.paddleHeight)
        ctx.fill(Path(paddle), with: .color(paddleColor))
        for x in [paddle.minX, paddle.maxX - 10] {
            ctx.fill(Path(CGRect(x: x, y: paddle.minY, width: 10, height: paddle.height)), with: .color(.white))
        }

        // Pelotas
        let r = Self.ballRadius
        for ball in balls {
            if let p = ball.trail.first {
                ctx.fill(Path(CGRect(x: p.x - r * 0.5, y: p.y - r * 0.5, width: r, height: r)), with: .color(Arcade.gray))
            }
            ctx.fill(Path(CGRect(x: ball.position.x - r, y: ball.position.y - r, width: r * 2, height: r * 2)), with: .color(.white))
        }

        // Vidas (pelotitas abajo a la izquierda)
        for i in 0..<max(0, lives - 1) where i < 8 {
            ctx.fill(Path(ellipseIn: CGRect(x: 10 + CGFloat(i) * 14, y: Self.height - 18, width: 9, height: 9)), with: .color(paddleColor))
        }

    }

    func drawText(_ ctx: GraphicsContext) {
        for drop in drops {
            ctx.arcadeText(drop.power.letter, size: 13, color: .black, at: drop.position)
        }
        if ballOnPaddle, !isOver, levelClearAt == nil, banner.map({ time >= $0.until }) ?? true {
            if Int(time * 2.5).isMultiple(of: 2) {
                ctx.arcadeText("Toca para lanzar", size: 17, color: Arcade.yellow, at: CGPoint(x: Self.width / 2, y: Self.paddleY - 70))
            }
        }
        if let banner, time < banner.until {
            SoloArcadeDraw.banner(
                ctx, at: CGPoint(x: Self.width / 2, y: Self.height * 0.62),
                title: banner.text, size: 30,
                color: isOver ? Arcade.red : Theme.accent
            )
        }
    }
}
