import SwiftUI

/// Un cuadro famoso hecho de ladrillos: una letra por ladrillo, que apunta a su color en `paleta`.
/// Los datos están en `RompecuadrosCuadros.swift` (generado por `herramientas/generar_cuadros.py`).
struct RompecuadrosCuadro {
    let id: String
    let titulo: String
    let autor: String
    let paleta: [UInt32]
    let filas: [String]

    /// Índice de color de cada ladrillo, fila por fila.
    var celdas: [Int8] {
        let letras = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        return filas.flatMap { fila in
            fila.map { Int8(letras.firstIndex(of: $0) ?? 0) }
        }
    }
}

struct RompecuadrosBall {
    var position: CGPoint
    var velocity: CGVector
}

enum RompecuadrosPower: CaseIterable {
    case x2, x3, x5, lluvia, ancha, fuego, vida

    var letter: String {
        switch self {
        case .x2: "x2"
        case .x3: "x3"
        case .x5: "x5"
        case .lluvia: "+8"
        case .ancha: "<>"
        case .fuego: "F"
        case .vida: "+1"
        }
    }

    var color: Color {
        switch self {
        case .x2: Arcade.yellow
        case .x3: Arcade.orange
        case .x5: Arcade.magenta
        case .lluvia: Arcade.cyan
        case .ancha: Arcade.green
        case .fuego: Arcade.red
        case .vida: .white
        }
    }

    /// Cuántas bolas salen de cada una (x2, x3, x5).
    var factor: Int? {
        switch self {
        case .x2: 2
        case .x3: 3
        case .x5: 5
        default: nil
        }
    }

    /// Probabilidad relativa de que caiga.
    var weight: Double {
        switch self {
        case .x2: 34
        case .x3: 22
        case .x5: 7
        case .lluvia: 14
        case .ancha: 11
        case .fuego: 7
        case .vida: 5
        }
    }
}

/// Letrero que sale donde se rompió un bloque con poder ("x5", "+1"…) y sube un poco.
struct RompecuadrosPopup {
    var position: CGPoint
    let text: String
    let color: Color
    let until: Double
}

/// Motor de Rompecuadros: un muro de 36 x 44 ladrillos que forma un cuadro famoso.
/// Las cápsulas x2, x3 y x5 multiplican todas las bolas en juego; un enjambre que se mete
/// detrás del muro se come el cuadro en segundos.
@MainActor
final class RompecuadrosEngine: SoloArcadeEngine {
    nonisolated static let width: CGFloat = 360
    nonisolated static let height: CGFloat = 640
    nonisolated static let columns = 36
    nonisolated static let rows = 44
    nonisolated static let cell: CGFloat = 10
    /// Hueco arriba del muro: ahí es donde las bolas se meten y hacen destrozos.
    nonisolated static let wallTop: CGFloat = 44
    nonisolated static let paddleY: CGFloat = 596
    nonisolated static let paddleHeight: CGFloat = 12
    nonisolated static let ballRadius: CGFloat = 4.5
    nonisolated static let startLives = 3
    /// Tope de bolas para que el teléfono nunca se trabe.
    nonisolated static let maxBalls = 600
    /// Cuando queda menos de esto del cuadro, lo que sobra se derrumba solo.
    nonisolated static let collapseFraction = 0.025

    let fieldSize = CGSize(width: RompecuadrosEngine.width, height: RompecuadrosEngine.height)
    let aimsWithTouch = true
    let paddleColor: Color
    let fx = Chispas()

    /// -1 = sin ladrillo; si no, índice en `colors`.
    private(set) var cells: [Int8] = []
    private(set) var colors: [Color] = []
    private(set) var bricksLeft = 0
    private(set) var bricksTotal = 0
    private(set) var balls: [RompecuadrosBall] = []
    private(set) var popups: [RompecuadrosPopup] = []
    private(set) var paddleX: CGFloat = RompecuadrosEngine.width / 2
    private(set) var ballOnPaddle = true
    private(set) var score = 0
    private(set) var lives = RompecuadrosEngine.startLives
    private(set) var level = 1
    private(set) var isOver = false
    /// El resto del cuadro se está derrumbando.
    private(set) var collapsing = false

    private var rng: SoloArcadeRandom
    /// Cuántas veces se ha multiplicado: cada ronda gira las copias un poco distinto.
    private var multiplicaciones = 0
    private var aimX: CGFloat?
    private var held: Set<SoloArcadeButton> = []
    private var time = 0.0
    private var wideUntil = 0.0
    private var fireUntil = 0.0
    private var banner: (text: String, subtitle: String?, until: Double)?
    private var levelClearAt: Double?
    private var bricksToDrop = 20
    /// Solo pruebas: el próximo bloque con poder trae este.
    private var forcedPower: RompecuadrosPower?
    private var broken = 0
    private var lastHaptic = 0.0
    /// Solo Debug (`-demoEnjambre 1`): juega solo y arma un enjambre, para capturas y medir rendimiento.
    var demo = false
    private var demoStage = 0

    var cuadro: RompecuadrosCuadro {
        let all = RompecuadrosCuadro.todos
        return all[(level - 1) % all.count]
    }

    init(paddleColor: Color = Arcade.cyan, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        self.paddleColor = paddleColor
        rng = SoloArcadeRandom(seed: seed)
        buildLevel()
    }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Vidas", value: "\(lives)", symbol: "heart.fill"),
            SoloArcadeHUDItem(title: "Bolas", value: "\(ballOnPaddle ? 1 : balls.count)", symbol: "circle.grid.3x3.fill"),
            SoloArcadeHUDItem(title: "Cuadro", value: "\(level)"),
        ]
    }

    var paddleWidth: CGFloat { time < wideUntil ? 124 : 80 }
    var onFire: Bool { time < fireUntil }
    private var ballSpeed: CGFloat { min(330 + CGFloat(level - 1) * 16, 470) }

    // MARK: Niveles

    private func buildLevel() {
        let c = cuadro
        colors = c.paleta.map { Color(hex: $0) }
        cells = c.celdas
        bricksTotal = cells.count
        bricksLeft = cells.count
        collapsing = false
        bricksToDrop = Int.random(in: 14...24, using: &rng)
        banner = (c.titulo, c.autor, time + 2.2)
        resetBall()
    }

    private func resetBall() {
        popups = []
        wideUntil = 0
        fireUntil = 0
        ballOnPaddle = true
        balls = [RompecuadrosBall(position: CGPoint(x: paddleX, y: Self.paddleY - Self.ballRadius - 1), velocity: .zero)]
    }

    /// Rectángulo del ladrillo en (columna, fila).
    static func rect(column c: Int, row r: Int) -> CGRect {
        CGRect(x: CGFloat(c) * cell, y: wallTop + CGFloat(r) * cell, width: cell, height: cell)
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

    func steer(by fraction: CGFloat) {
        aimX = nil
        paddleX = clampPaddle(paddleX + fraction * Self.width * 1.35)
    }

    func launch() {
        guard ballOnPaddle, !isOver, levelClearAt == nil else { return }
        ballOnPaddle = false
        let angle = CGFloat.random(in: -0.35...0.35, using: &rng)
        balls = balls.map { ball in
            var b = ball
            b.velocity = CGVector(dx: sin(angle) * ballSpeed, dy: -cos(angle) * ballSpeed)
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

        if let levelClearAt {
            if time >= levelClearAt {
                self.levelClearAt = nil
                level += 1
                buildLevel()
            }
            return
        }

        if demo { demoStep() }
        if let aimX {
            paddleX += (aimX - paddleX) * min(1, CGFloat(dt) * 22)
        }
        if held.contains(.left) { paddleX -= 460 * CGFloat(dt) }
        if held.contains(.right) { paddleX += 460 * CGFloat(dt) }
        paddleX = clampPaddle(paddleX)

        if ballOnPaddle {
            for i in balls.indices {
                balls[i].position = CGPoint(x: paddleX, y: Self.paddleY - Self.ballRadius - 1)
            }
        } else {
            let steps = max(1, Int(ceil(dt / (1.0 / 240.0))))
            let h = CGFloat(dt) / CGFloat(steps)
            for _ in 0..<steps where !ballOnPaddle && levelClearAt == nil { physics(h) }
        }

        updatePopups(dt)
        if collapsing { collapseStep() }
    }

    private func physics(_ h: CGFloat) {
        let r = Self.ballRadius
        let speed = ballSpeed
        let fire = onFire
        var i = 0
        while i < balls.count {
            var b = balls[i]
            b.position.x += b.velocity.dx * h
            b.position.y += b.velocity.dy * h

            if b.position.x < r { b.position.x = r; b.velocity.dx = abs(b.velocity.dx); wallSound() }
            if b.position.x > Self.width - r { b.position.x = Self.width - r; b.velocity.dx = -abs(b.velocity.dx); wallSound() }
            if b.position.y < r { b.position.y = r; b.velocity.dy = abs(b.velocity.dy); wallSound() }

            // Paleta: donde pega cambia el ángulo.
            let half = paddleWidth / 2
            if b.velocity.dy > 0,
               b.position.y + r >= Self.paddleY, b.position.y - r <= Self.paddleY + Self.paddleHeight,
               abs(b.position.x - paddleX) <= half + r {
                let rel = max(-1, min(1, (b.position.x - paddleX) / half))
                let angle = rel * (.pi * 0.36)
                b.velocity = CGVector(dx: sin(angle) * speed, dy: -cos(angle) * speed)
                b.position.y = Self.paddleY - r
                Sonido.play(.rebote, volumen: 0.7)
                if balls.count < 40 {
                    fx.estallido(en: CGPoint(x: b.position.x, y: Self.paddleY), color: paddleColor, cantidad: 4, velocidad: 110, direccion: -.pi / 2, apertura: .pi * 0.8)
                }
            }

            // Ladrillos: solo se revisan las celdas que toca la bola.
            if b.position.y + r >= Self.wallTop, b.position.y - r < Self.wallTop + CGFloat(Self.rows) * Self.cell {
                collide(&b, fire: fire)
            }

            // Que ninguna bola se quede rebotando casi de lado para siempre, y rapidez pareja.
            let s = hypot(b.velocity.dx, b.velocity.dy)
            if s > 0 {
                var v = b.velocity
                if abs(v.dy) < s * 0.25 {
                    v.dy = (v.dy < 0 ? -1 : 1) * s * 0.25
                    v.dx = (v.dx < 0 ? -1 : 1) * s * sqrt(1 - 0.0625)
                }
                let k = speed / hypot(v.dx, v.dy)
                b.velocity = CGVector(dx: v.dx * k, dy: v.dy * k)
            }

            if b.position.y - r > Self.height {
                balls.swapAt(i, balls.count - 1)
                balls.removeLast()
                continue
            }
            balls[i] = b
            i += 1
        }
        if balls.isEmpty, !ballOnPaddle, levelClearAt == nil { loseLife() }
    }

    private func collide(_ b: inout RompecuadrosBall, fire: Bool) {
        let r = Self.ballRadius
        let c0 = max(0, Int(floor((b.position.x - r) / Self.cell)))
        let c1 = min(Self.columns - 1, Int(floor((b.position.x + r) / Self.cell)))
        let r0 = max(0, Int(floor((b.position.y - r - Self.wallTop) / Self.cell)))
        let r1 = min(Self.rows - 1, Int(floor((b.position.y + r - Self.wallTop) / Self.cell)))
        guard c0 <= c1, r0 <= r1 else { return }

        var best: (index: Int, rect: CGRect, d2: CGFloat)?
        for row in r0...r1 {
            for col in c0...c1 {
                let index = row * Self.columns + col
                guard cells[index] >= 0 else { continue }
                let rect = Self.rect(column: col, row: row)
                let cx = min(max(b.position.x, rect.minX), rect.maxX)
                let cy = min(max(b.position.y, rect.minY), rect.maxY)
                let dx = b.position.x - cx, dy = b.position.y - cy
                let d2 = dx * dx + dy * dy
                guard d2 <= r * r else { continue }
                if fire {
                    breakBrick(index)
                } else if best == nil || d2 < best!.d2 {
                    best = (index, rect, d2)
                }
            }
        }
        guard let best else { return }
        let rect = best.rect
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
        breakBrick(best.index)
    }

    /// Escala de cinco notas: el enjambre suena a melodía y no a ruido.
    private static let notes = [0, 2, 4, 7, 9, 12, 14, 16, 19, 16, 14, 12, 9, 7, 4, 2]

    private func breakBrick(_ index: Int) {
        let colorIndex = Int(cells[index])
        guard colorIndex >= 0 else { return }
        cells[index] = -1
        bricksLeft -= 1
        broken += 1
        score += 10 * level
        let center = CGPoint(x: CGFloat(index % Self.columns) * Self.cell + Self.cell / 2,
                             y: Self.wallTop + CGFloat(index / Self.columns) * Self.cell + Self.cell / 2)
        let color = colors[colorIndex]
        fx.estallido(en: center, color: color, cantidad: balls.count > 60 ? 2 : 5, velocidad: 150, lado: 3, vida: 0.45, gravedad: 320)
        Sonido.play(.ficha, notas: Self.notes[broken % Self.notes.count], volumen: 0.65)
        if time - lastHaptic > 0.07 {
            lastHaptic = time
            Haptics.tap()
        }

        // Algunos bloques esconden un poder: se activa al instante, sin atrapar nada.
        bricksToDrop -= 1
        if bricksToDrop <= 0, !collapsing {
            bricksToDrop = Int.random(in: 22...40, using: &rng)
            apply(forcedPower ?? randomPower(), at: center)
            forcedPower = nil
        }

        if !collapsing, Double(bricksLeft) <= Double(bricksTotal) * Self.collapseFraction {
            collapsing = true
            banner = ("¡Se derrumba!", nil, time + 1.2)
            Sonido.play(.explosionGrande)
            Impacto.golpe(.medio, color: Arcade.yellow)
            Haptics.thud()
        }
        if bricksLeft == 0 { levelCleared() }
    }

    private func randomPower() -> RompecuadrosPower {
        let all = RompecuadrosPower.allCases
        let total = all.reduce(0) { $0 + $1.weight }
        var pick = Double.random(in: 0..<total, using: &rng)
        for power in all {
            if pick < power.weight { return power }
            pick -= power.weight
        }
        return .x2
    }

    /// Lo que queda del cuadro cae en cascada (unos cuantos ladrillos por cuadro).
    private func collapseStep() {
        var removed = 0
        while removed < 14, bricksLeft > 0 {
            let index = Int.random(in: 0..<cells.count, using: &rng)
            if cells[index] >= 0 {
                breakBrick(index)
                removed += 1
            } else if let next = cells.firstIndex(where: { $0 >= 0 }) {
                breakBrick(next)
                removed += 1
            }
        }
    }

    private func levelCleared() {
        collapsing = false
        levelClearAt = time + 2.0
        let bonus = 500 * level
        score += bonus
        popups = []
        balls = balls.map { var b = $0; b.velocity = .zero; return b }
        banner = ("¡Cuadro destruido!", "+\(bonus) puntos", time + 2.0)
        Haptics.success()
        Sonido.play(.nivel)
        Impacto.golpe(.medio, color: Arcade.green)
        fx.onda(en: CGPoint(x: Self.width / 2, y: Self.wallTop + CGFloat(Self.rows) * Self.cell / 2), color: Arcade.yellow, radio: 160)
    }

    private func wallSound() {
        if balls.count < 30 { Sonido.play(.pared, volumen: 0.4) }
    }

    // MARK: Poderes

    private func updatePopups(_ dt: Double) {
        popups = popups.compactMap { popup in
            guard time < popup.until else { return nil }
            var p = popup
            p.position.y -= CGFloat(dt) * 40
            return p
        }
    }

    /// Activa un poder en el acto, donde se rompió el bloque que lo tenía.
    func apply(_ power: RompecuadrosPower, at point: CGPoint? = nil) {
        let origin = point ?? CGPoint(x: paddleX, y: Self.paddleY)
        Haptics.success()
        fx.estallido(en: origin, color: power.color, cantidad: 22, velocidad: 220, lado: 4, vida: 0.6)
        fx.onda(en: origin, color: power.color, radio: 34)
        popups.append(RompecuadrosPopup(position: origin, text: power.letter, color: power.color, until: time + 0.9))
        if popups.count > 8 { popups.removeFirst() }
        score += 25
        if let factor = power.factor {
            let before = balls.count
            multiply(by: factor)
            Sonido.play(.poder, notas: factor * 2)
            Impacto.golpe(factor >= 5 ? .medio : .leve, color: power.color)
            banner = ("x\(factor)  \(before) → \(balls.count) bolas", nil, time + 1.0)
            return
        }
        Sonido.play(.poder)
        switch power {
        case .lluvia:
            if ballOnPaddle { launch() }
            // Ocho bolas nuevas salen en estrella desde el bloque.
            for k in 0..<8 where balls.count < Self.maxBalls {
                let angle = CGFloat(k) / 8 * 2 * .pi + 0.2
                balls.append(RompecuadrosBall(
                    position: origin,
                    velocity: CGVector(dx: cos(angle) * ballSpeed, dy: sin(angle) * ballSpeed)
                ))
            }
            banner = ("¡Lluvia de bolas!", nil, time + 1.0)
        case .ancha:
            wideUntil = time + 12
            banner = ("¡Paleta ancha!", nil, time + 1.0)
        case .fuego:
            fireUntil = time + 6
            banner = ("¡Bolas de fuego!", nil, time + 1.0)
        case .vida:
            lives += 1
            banner = ("¡Vida extra!", nil, time + 1.0)
        default:
            break
        }
    }

    /// Cada bola en juego se vuelve `factor` bolas, abiertas en abanico.
    func multiply(by factor: Int) {
        guard !ballOnPaddle, factor > 1 else { return }
        multiplicaciones += 1
        // Desfase de esta ronda (ángulo dorado): así una copia nueva no sale por el mismo camino
        // que una copia de la ronda anterior y las bolas no viajan encimadas.
        let fase = (CGFloat(multiplicaciones) * 0.618).truncatingRemainder(dividingBy: 1)
        let desfase = (fase - 0.5) * 0.28
        var extra: [RompecuadrosBall] = []
        for b in balls {
            for j in 1..<factor {
                guard balls.count + extra.count < Self.maxBalls else { break }
                let side: CGFloat = j.isMultiple(of: 2) ? -1 : 1
                // Un poco de azar para que las copias no sigan el mismo camino que otras bolas.
                let turn = side * 0.28 * CGFloat((j + 1) / 2) + desfase + CGFloat.random(in: -0.04...0.04, using: &rng)
                let c = cos(turn), s = sin(turn)
                let v = CGVector(dx: b.velocity.dx * c - b.velocity.dy * s, dy: b.velocity.dx * s + b.velocity.dy * c)
                extra.append(RompecuadrosBall(position: b.position, velocity: v))
            }
        }
        balls += extra
    }

    private func loseLife() {
        lives -= 1
        Haptics.thud()
        Sonido.play(lives <= 0 ? .derrota : .choque)
        Impacto.golpe(.fuerte, color: Arcade.red)
        if lives <= 0 {
            isOver = true
            balls = []
            banner = ("Fin del juego", nil, .infinity)
            Haptics.error()
        } else {
            banner = (lives == 1 ? "¡Última vida!" : "Te quedan \(lives) vidas", nil, time + 1.3)
            resetBall()
        }
    }

    private func demoStep() {
        if ballOnPaddle {
            if banner.map({ time >= $0.until }) ?? true { launch() }
            return
        }
        if demoStage < 3, time > 4 + Double(demoStage) * 2.5 {
            demoStage += 1
            apply(demoStage == 1 ? .x5 : demoStage == 2 ? .x3 : .x2)
        }
        let falling = balls.filter { $0.velocity.dy > 0 }.max { $0.position.y < $1.position.y }
        aimX = falling?.position.x ?? balls.first?.position.x
    }

    // MARK: Solo para pruebas

    /// Deja en el muro solo los ladrillos indicados (columna, fila) y pone estas bolas en juego.
    /// `total` hace como si el cuadro completo tuviera más ladrillos (para probar el derrumbe).
    /// `poder` hace que el primer bloque que se rompa traiga ese poder.
    func cargarPrueba(ladrillos: [(Int, Int)], bolas: [RompecuadrosBall], total: Int? = nil, poder: RompecuadrosPower? = nil) {
        cells = Array(repeating: -1, count: Self.columns * Self.rows)
        for (c, r) in ladrillos { cells[r * Self.columns + c] = 0 }
        bricksLeft = ladrillos.count
        bricksTotal = total ?? max(ladrillos.count, 1)
        banner = nil
        balls = bolas
        ballOnPaddle = bolas.isEmpty
        popups = []
        bricksToDrop = poder == nil ? 1000 : 1
        forcedPower = poder
    }

    /// ¿Sigue el ladrillo en (columna, fila)?
    func ladrilloEn(columna c: Int, fila r: Int) -> Bool { cells[r * Self.columns + c] >= 0 }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext) {
        ctx.fill(Path(CGRect(origin: .zero, size: fieldSize)), with: .color(.black))

        // El cuadro: tramos seguidos del mismo color van en un solo rectángulo, y un trazo por color.
        var paths = Array(repeating: Path(), count: colors.count)
        for row in 0..<Self.rows {
            var col = 0
            let base = row * Self.columns
            while col < Self.columns {
                let color = cells[base + col]
                guard color >= 0 else { col += 1; continue }
                var end = col + 1
                while end < Self.columns, cells[base + end] == color { end += 1 }
                paths[Int(color)].addRect(CGRect(x: CGFloat(col) * Self.cell, y: Self.wallTop + CGFloat(row) * Self.cell,
                                                 width: CGFloat(end - col) * Self.cell, height: Self.cell))
                col = end
            }
        }
        for (k, path) in paths.enumerated() where !path.isEmpty {
            ctx.fill(path, with: .color(colors[k]))
        }

        // Paleta
        let paddle = CGRect(x: paddleX - paddleWidth / 2, y: Self.paddleY, width: paddleWidth, height: Self.paddleHeight)
        ctx.fill(Path(paddle), with: .color(paddleColor))
        for x in [paddle.minX, paddle.maxX - 10] {
            ctx.fill(Path(CGRect(x: x, y: paddle.minY, width: 10, height: paddle.height)), with: .color(.white))
        }

        // Bolas: todas en un solo trazo.
        let r = Self.ballRadius
        var ballPath = Path()
        for ball in balls {
            ballPath.addRect(CGRect(x: ball.position.x - r, y: ball.position.y - r, width: r * 2, height: r * 2))
        }
        if onFire {
            ctx.fill(ballPath, with: .color(Arcade.orange))
        } else {
            ctx.fill(ballPath, with: .color(.white))
        }

        // Vidas
        for i in 0..<max(0, lives - 1) where i < 8 {
            ctx.fill(Path(CGRect(x: 10 + CGFloat(i) * 14, y: Self.height - 18, width: 9, height: 9)), with: .color(paddleColor))
        }
    }

    func drawText(_ ctx: GraphicsContext) {
        for popup in popups {
            ctx.arcadeText(popup.text, size: 27, color: popup.color, at: popup.position)
        }
        if ballOnPaddle, !isOver, levelClearAt == nil, banner.map({ time >= $0.until }) ?? true {
            if Int(time * 2.5).isMultiple(of: 2) {
                ctx.arcadeText("Toca para lanzar", size: 17, color: Arcade.yellow, at: CGPoint(x: Self.width / 2, y: Self.paddleY - 60))
            }
        }
        if let banner, time < banner.until {
            // Arriba, en la franja sobre el cuadro: así no tapa las bolas ni la paleta.
            let color = isOver ? Arcade.red : Theme.accent
            let strip = CGRect(x: 0, y: 0, width: Self.width, height: Self.wallTop)
            ctx.fill(Path(strip), with: .color(.black))
            ctx.stroke(Path(strip.insetBy(dx: 1.5, dy: 1.5)), with: .color(color), lineWidth: 3)
            if let subtitle = banner.subtitle {
                ctx.arcadeText(banner.text, size: 17, color: color, at: CGPoint(x: Self.width / 2, y: 16))
                ctx.arcadeText(subtitle, size: 10, color: .white, at: CGPoint(x: Self.width / 2, y: 33))
            } else {
                ctx.arcadeText(banner.text, size: 20, color: color, at: CGPoint(x: Self.width / 2, y: Self.wallTop / 2))
            }
        }
    }
}
