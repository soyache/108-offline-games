import SwiftUI

struct SerpientePoint: Hashable {
    var x: Int
    var y: Int
    init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    static func + (a: SerpientePoint, b: SerpientePoint) -> SerpientePoint { SerpientePoint(a.x + b.x, a.y + b.y) }
    static prefix func - (a: SerpientePoint) -> SerpientePoint { SerpientePoint(-a.x, -a.y) }

    static let up = SerpientePoint(0, -1)
    static let down = SerpientePoint(0, 1)
    static let left = SerpientePoint(-1, 0)
    static let right = SerpientePoint(1, 0)
}

/// Motor de Serpiente: come manzanas, crece y no choques con las paredes ni contigo.
/// Cada 5 manzanas aparece una estrella dorada que vale más pero desaparece pronto.
@MainActor
final class SerpienteEngine: SoloArcadeEngine {
    nonisolated static let columns = 17
    nonisolated static let rows = 21
    nonisolated static let cell: CGFloat = 24
    nonisolated static let foodPoints = 10
    nonisolated static let bonusPoints = 50

    let fieldSize = CGSize(width: SerpienteEngine.cell * CGFloat(SerpienteEngine.columns), height: SerpienteEngine.cell * CGFloat(SerpienteEngine.rows))
    let color: Color

    /// Cabeza primero.
    private(set) var body: [SerpientePoint]
    private var previousBody: [SerpientePoint]
    private(set) var direction = SerpientePoint.right
    private var turns: [SerpientePoint] = []
    private(set) var food: SerpientePoint
    private(set) var bonus: SerpientePoint?
    private var bonusUntil = 0.0
    private(set) var eaten = 0
    private(set) var score = 0
    private(set) var isOver = false

    let fx = Chispas()
    private var rng: SoloArcadeRandom
    private var stepTimer = 0.0
    private var time = 0.0
    /// La serpiente espera quieta hasta la primera flecha.
    private(set) var waiting = true
    private var deathTime: Double?
    private var popups: [(text: String, at: CGPoint, born: Double)] = []

    init(color: Color = Arcade.green, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        self.color = color
        rng = SoloArcadeRandom(seed: seed)
        let y = Self.rows / 2
        body = [SerpientePoint(5, y), SerpientePoint(4, y), SerpientePoint(3, y), SerpientePoint(2, y)]
        previousBody = body
        food = SerpientePoint(Self.columns - 5, y)
    }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Largo", value: "\(body.count)"),
            SoloArcadeHUDItem(title: "Manzanas", value: "\(eaten)", symbol: "leaf.fill"),
        ]
    }

    /// Segundos por casilla: empieza tranquila y acelera con cada manzana.
    var stepInterval: Double { max(0.065, 0.145 - Double(eaten) * 0.0028) }

    // MARK: Ciclo

    func update(dt: Double) {
        time += dt
        guard !isOver else { return }
        if waiting { return }
        if bonus != nil, time > bonusUntil { bonus = nil }
        stepTimer += dt
        while stepTimer >= stepInterval, !isOver {
            stepTimer -= stepInterval
            advance()
        }
    }

    /// Avanza una casilla. Público para las pruebas.
    func advance() {
        guard !isOver else { return }
        if !turns.isEmpty { direction = turns.removeFirst() }
        let head = body[0] + direction
        let grows = head == food || head == bonus

        let inside = head.x >= 0 && head.x < Self.columns && head.y >= 0 && head.y < Self.rows
        let obstacles = grows ? body : Array(body.dropLast())
        if !inside || obstacles.contains(head) {
            die()
            return
        }

        previousBody = body
        body.insert(head, at: 0)
        if grows {
            previousBody.append(previousBody[previousBody.count - 1])
            if head == food {
                eaten += 1
                score += Self.foodPoints
                popups.append(("+\(Self.foodPoints)", center(head), time))
                Haptics.hit()
                // Escala que sube con cada manzana y vuelve a empezar cada 5.
                Sonido.play(.comer, notas: [0, 2, 4, 7, 9][(eaten - 1) % 5])
                fx.estallido(en: center(head), color: Arcade.red, cantidad: 12, velocidad: 140)
                if eaten.isMultiple(of: 5) { spawnBonus() }
                placeFood()
            } else {
                score += Self.bonusPoints
                popups.append(("+\(Self.bonusPoints)", center(head), time))
                bonus = nil
                Haptics.success()
                Sonido.play(.moneda)
                Impacto.golpe(.leve, color: Arcade.yellow)
                fx.estallido(en: center(head), color: Arcade.yellow, cantidad: 28, velocidad: 220, lado: 5, vida: 0.7)
            }
        } else {
            body.removeLast()
        }
        popups.removeAll { time - $0.born > 0.8 }
    }

    private func die() {
        isOver = true
        deathTime = time
        previousBody = body
        Haptics.error()
        Sonido.play(.choque)
        Sonido.play(.derrota, volumen: 0.8)
        Impacto.golpe(.fuerte, color: Arcade.red)
        for (k, c) in body.enumerated() where k < 40 { fx.estallido(en: center(c), color: color, cantidad: 4, velocidad: 120, vida: 0.8) }
    }

    private func freeCells() -> [SerpientePoint] {
        let taken = Set(body).union([food, bonus].compactMap { $0 })
        var cells: [SerpientePoint] = []
        for y in 0..<Self.rows {
            for x in 0..<Self.columns where !taken.contains(SerpientePoint(x, y)) {
                cells.append(SerpientePoint(x, y))
            }
        }
        return cells
    }

    private func placeFood() {
        let free = freeCells()
        guard let cell = free.randomElement(using: &rng) else {
            // ¡Llenó todo el tablero!
            isOver = true
            return
        }
        food = cell
    }

    private func spawnBonus() {
        guard let cell = freeCells().randomElement(using: &rng) else { return }
        bonus = cell
        bonusUntil = time + 6
    }

    // MARK: Controles

    func turn(_ newDirection: SerpientePoint) {
        guard !isOver else { return }
        waiting = false
        let last = turns.last ?? direction
        guard newDirection != last, newDirection != -last, turns.count < 2 else { return }
        turns.append(newDirection)
    }

    func press(_ button: SoloArcadeButton) {
        switch button {
        case .up: turn(.up)
        case .down: turn(.down)
        case .left: turn(.left)
        case .right: turn(.right)
        default: break
        }
    }

    func fieldSwipe(_ direction: SoloArcadeButton) { press(direction) }

    func fieldTap() { waiting = false }

    /// Solo para pruebas.
    func load(body: [SerpientePoint], direction: SerpientePoint, food: SerpientePoint) {
        self.body = body
        self.previousBody = body
        self.direction = direction
        self.food = food
        self.turns = []
        self.waiting = false
    }

    // MARK: Dibujo

    private func center(_ p: SerpientePoint) -> CGPoint {
        CGPoint(x: (CGFloat(p.x) + 0.5) * Self.cell, y: (CGFloat(p.y) + 0.5) * Self.cell)
    }

    func draw(_ ctx: GraphicsContext) {
        let cell = Self.cell
        // Tablero a cuadros
        ctx.fill(Path(CGRect(origin: .zero, size: fieldSize)), with: .color(.black))
        var checker = Path()
        for y in 0..<Self.rows {
            for x in 0..<Self.columns where (x + y).isMultiple(of: 2) {
                checker.addRect(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell))
            }
        }
        ctx.fill(checker, with: .color(Color(hex: 0x002E16)))

        // Manzana
        let f = center(food)
        let bob: CGFloat = Int(time * 3).isMultiple(of: 2) ? 0 : 2
        ctx.fill(Path(ellipseIn: CGRect(x: f.x - 9, y: f.y - 8 + bob, width: 18, height: 17)), with: .color(Arcade.red))
        ctx.fill(Path(ellipseIn: CGRect(x: f.x - 5, y: f.y - 5 + bob, width: 5, height: 4)), with: .color(.white))
        var leaf = Path()
        leaf.addEllipse(in: CGRect(x: f.x + 1, y: f.y - 13 + bob, width: 8, height: 5))
        ctx.fill(leaf, with: .color(Arcade.green))
        var stem = Path()
        stem.move(to: CGPoint(x: f.x, y: f.y - 7 + bob))
        stem.addLine(to: CGPoint(x: f.x + 1, y: f.y - 12 + bob))
        ctx.stroke(stem, with: .color(Arcade.orange), lineWidth: 2)

        // Estrella dorada
        if let bonus {
            let b = center(bonus)
            let remaining = bonusUntil - time
            let visible = remaining > 2 || Int(time * 8).isMultiple(of: 2)
            if visible {
                let star = SoloArcadeDraw.star(center: b, outer: 11, inner: 5, rotation: time * 1.5)
                ctx.fill(star, with: .color(Arcade.yellow))
            }
        }

        // Serpiente (interpolada entre casillas para que se mueva suave)
        let t = CGFloat(isOver ? 1 : min(1, max(0, stepTimer / stepInterval)))
        var points: [CGPoint] = []
        if body.count >= 2 {
            func lerp(_ a: SerpientePoint, _ b: SerpientePoint) -> CGPoint {
                let pa = center(a), pb = center(b)
                return CGPoint(x: pa.x + (pb.x - pa.x) * t, y: pa.y + (pb.y - pa.y) * t)
            }
            let n = body.count
            // La cabeza avanza hacia la siguiente casilla solo de forma visual.
            let nextHead = body[0] + (turns.first ?? direction)
            let headTarget = isOver ? body[0] : nextHead
            points.append(isOver ? center(body[0]) : lerp(body[0], headTarget))
            for i in 0..<(n - 1) { points.append(center(body[i])) }
            points.append(lerp(body[n - 1], body[n - 2]))
        } else {
            points = body.map(center)
        }

        var path = Path()
        path.addLines(points)
        let dead = isOver && deathTime != nil
        let main = dead ? Arcade.gray : color
        ctx.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: cell * 0.86, lineCap: .square, lineJoin: .miter))
        ctx.stroke(path, with: .color(main), style: StrokeStyle(lineWidth: cell * 0.74, lineCap: .square, lineJoin: .miter))
        // Escamas: un cuadrito negro en cada casilla del cuerpo.
        var scales = Path()
        for p in points.dropFirst(2) { scales.addRect(CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)) }
        ctx.fill(scales, with: .color(.black))

        // Cabeza con ojos
        if let head = points.first {
            let d = direction
            let forward = CGPoint(x: CGFloat(d.x), y: CGFloat(d.y))
            let side = CGPoint(x: -forward.y, y: forward.x)
            ctx.fill(Path(CGRect(x: head.x - cell * 0.45, y: head.y - cell * 0.45, width: cell * 0.9, height: cell * 0.9)), with: .color(main))
            for s: CGFloat in [-1, 1] {
                let e = CGPoint(x: head.x + forward.x * 4 + side.x * 5 * s, y: head.y + forward.y * 4 + side.y * 5 * s)
                ctx.fill(Path(ellipseIn: CGRect(x: e.x - 3.5, y: e.y - 3.5, width: 7, height: 7)), with: .color(.white))
                let pupil = dead ? CGPoint(x: e.x, y: e.y) : CGPoint(x: e.x + forward.x * 1.5, y: e.y + forward.y * 1.5)
                ctx.fill(Path(ellipseIn: CGRect(x: pupil.x - 1.8, y: pupil.y - 1.8, width: 3.6, height: 3.6)), with: .color(.black))
            }
        }

    }

    func drawText(_ ctx: GraphicsContext) {
        // Puntos flotantes
        for popup in popups {
            let age = time - popup.born
            guard age < 0.8 else { continue }
            ctx.draw(
                Text(popup.text)
                    .font(Arcade.font(16))
                    .foregroundStyle(Theme.accent),
                at: CGPoint(x: popup.at.x, y: popup.at.y - 14 - CGFloat(age) * 30)
            )
        }

        if waiting {
            SoloArcadeDraw.banner(ctx, at: CGPoint(x: fieldSize.width / 2, y: fieldSize.height * 0.32), title: "¿Listo?", subtitle: "Desliza o usa las flechas", size: 34, color: Theme.accent)
        }
        if isOver && deathTime != nil {
            if time - (deathTime ?? time) < 0.12 { ctx.fill(Path(CGRect(origin: .zero, size: fieldSize)), with: .color(Arcade.red)) }
            SoloArcadeDraw.banner(ctx, at: CGPoint(x: fieldSize.width / 2, y: fieldSize.height * 0.4), title: "¡Choque!", size: 36, color: Arcade.red)
        }
    }
}
