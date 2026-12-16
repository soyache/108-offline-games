import SwiftUI

/// Motor de Defensa Estelar: oleadas de naves enemigas en formación que bajan poco a poco.
/// Tu nave dispara sola mientras mantienes el botón o el dedo sobre la cancha.
@MainActor
final class DefensaEngine: SoloArcadeEngine {
    nonisolated static let width: CGFloat = 360
    nonisolated static let height: CGFloat = 540
    nonisolated static let shipY: CGFloat = 500
    nonisolated static let rows = 5
    nonisolated static let columns = 8
    nonisolated static let spacingX: CGFloat = 36
    nonisolated static let spacingY: CGFloat = 30
    nonisolated static let alienWidth: CGFloat = 24
    nonisolated static let alienHeight: CGFloat = 18
    nonisolated static let startLives = 3
    /// Si la formación llega a esta altura, perdiste.
    nonisolated static let invasionLine: CGFloat = 468

    let fieldSize = CGSize(width: DefensaEngine.width, height: DefensaEngine.height)
    let aimsWithTouch = true
    let shipColor: Color

    /// `alive[fila][columna]`
    private(set) var alive: [[Bool]]
    private(set) var formation = CGPoint(x: 40, y: 80)
    private var formationDirection: CGFloat = 1
    private(set) var shipX: CGFloat = DefensaEngine.width / 2
    private(set) var shots: [CGPoint] = []
    private(set) var enemyShots: [CGPoint] = []
    /// Escudos: bloquecitos destructibles.
    private(set) var shields: [CGRect] = []
    private(set) var score = 0
    private(set) var lives = DefensaEngine.startLives
    private(set) var wave = 1
    private(set) var isOver = false

    let fx = Chispas()
    private var rng: SoloArcadeRandom
    private var time = 0.0
    private var fireCooldown = 0.0
    private var enemyFireTimer = 1.5
    private var firing = false
    private var touchFiring = false
    private var aimX: CGFloat?
    private var held: Set<SoloArcadeButton> = []
    private var invulnerableUntil = 0.0
    private var respawnAt: Double?
    private var waveClearAt: Double?
    private var saucer: (x: CGFloat, direction: CGFloat, value: Int)?
    private var nextSaucer = 20.0
    private var explosions: [(position: CGPoint, born: Double, color: Color, big: Bool)] = []
    private var popups: [(text: String, position: CGPoint, born: Double)] = []
    private var banner: (text: String, until: Double)?

    init(shipColor: Color = Arcade.cyan, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        self.shipColor = shipColor
        rng = SoloArcadeRandom(seed: seed)
        alive = Array(repeating: Array(repeating: true, count: Self.columns), count: Self.rows)
        startWave()
        banner = ("Oleada 1", 1.5)
    }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Vidas", value: "\(lives)", symbol: "heart.fill"),
            SoloArcadeHUDItem(title: "Oleada", value: "\(wave)"),
        ]
    }

    var aliveCount: Int { alive.reduce(0) { $0 + $1.filter { $0 }.count } }

    /// Puntos según la fila (las de arriba valen más).
    static func points(row: Int) -> Int {
        switch row {
        case 0: 30
        case 1, 2: 20
        default: 10
        }
    }

    func alienCenter(row: Int, column: Int) -> CGPoint {
        CGPoint(x: formation.x + CGFloat(column) * Self.spacingX, y: formation.y + CGFloat(row) * Self.spacingY)
    }

    private func startWave() {
        alive = Array(repeating: Array(repeating: true, count: Self.columns), count: Self.rows)
        formation = CGPoint(x: 40, y: 70 + CGFloat(min(wave - 1, 6)) * 10)
        formationDirection = 1
        shots = []
        enemyShots = []
        buildShields()
    }

    private func buildShields() {
        shields = []
        let block: CGFloat = 6
        let count = 4
        let shieldWidth = block * 7
        let spacing = (Self.width - CGFloat(count) * shieldWidth) / CGFloat(count + 1)
        for s in 0..<count {
            let x0 = spacing + CGFloat(s) * (shieldWidth + spacing)
            let y0: CGFloat = 420
            for r in 0..<4 {
                for c in 0..<7 {
                    // Forma de arco: hueco abajo al centro y esquinas superiores recortadas
                    if r == 3 && (2...4).contains(c) { continue }
                    if r == 0 && (c == 0 || c == 6) { continue }
                    shields.append(CGRect(x: x0 + CGFloat(c) * block, y: y0 + CGFloat(r) * block, width: block, height: block))
                }
            }
        }
    }

    // MARK: Controles

    func press(_ button: SoloArcadeButton) {
        switch button {
        case .action, .up: firing = true
        default: held.insert(button)
        }
    }

    func release(_ button: SoloArcadeButton) {
        switch button {
        case .action, .up: firing = false
        default: held.remove(button)
        }
    }

    func fieldAim(x: CGFloat, touching: Bool) {
        aimX = touching ? x * Self.width : nil
        touchFiring = touching
    }

    func steer(by fraction: CGFloat) {
        aimX = nil
        shipX = min(Self.width - 18, max(18, shipX + fraction * Self.width * 1.35))
    }

    // MARK: Ciclo

    func update(dt: Double) {
        time += dt
        guard !isOver else { return }
        explosions.removeAll { time - $0.born > 0.7 }
        popups.removeAll { time - $0.born > 0.9 }

        if let waveClearAt {
            if time >= waveClearAt {
                self.waveClearAt = nil
                wave += 1
                startWave()
                banner = ("Oleada \(wave)", time + 1.5)
            }
            moveShots(dt)
            return
        }

        let shipAlive = respawnAt == nil
        if let respawnAt, time >= respawnAt {
            self.respawnAt = nil
            invulnerableUntil = time + 1.8
        }

        // Nave
        if shipAlive {
            if let aimX { shipX += (aimX - shipX) * min(1, CGFloat(dt) * 14) }
            if held.contains(.left) { shipX -= 240 * CGFloat(dt) }
            if held.contains(.right) { shipX += 240 * CGFloat(dt) }
            shipX = min(Self.width - 18, max(18, shipX))

            fireCooldown -= dt
            if (firing || touchFiring), fireCooldown <= 0, shots.count < 3 {
                shots.append(CGPoint(x: shipX, y: Self.shipY - 16))
                fireCooldown = 0.32
                Sonido.play(.disparo, volumen: 0.55)
            }
        }

        moveFormation(dt)
        moveShots(dt)
        enemyFire(dt)
        updateSaucer(dt)
        checkHits()
    }

    private func formationBounds() -> (minX: CGFloat, maxX: CGFloat, maxY: CGFloat)? {
        var minX = CGFloat.infinity, maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
        for r in 0..<Self.rows {
            for c in 0..<Self.columns where alive[r][c] {
                let p = alienCenter(row: r, column: c)
                minX = min(minX, p.x - Self.alienWidth / 2)
                maxX = max(maxX, p.x + Self.alienWidth / 2)
                maxY = max(maxY, p.y + Self.alienHeight / 2)
            }
        }
        return minX.isFinite ? (minX, maxX, maxY) : nil
    }

    /// Rapidez lateral: sube con la oleada y cuantas menos naves queden.
    var formationSpeed: CGFloat {
        let total = CGFloat(Self.rows * Self.columns)
        let remaining = CGFloat(max(aliveCount, 1))
        return (16 + CGFloat(wave) * 4) * (1 + 3 * (1 - remaining / total))
    }

    private func moveFormation(_ dt: Double) {
        formation.x += formationDirection * formationSpeed * CGFloat(dt)
        guard let bounds = formationBounds() else { return }
        if bounds.maxX > Self.width - 8 || bounds.minX < 8 {
            formation.x -= formationDirection * formationSpeed * CGFloat(dt)
            formationDirection *= -1
            formation.y += 12
            Sonido.play(.pared, notas: -12)
        }
        if let b = formationBounds() {
            // Las naves borran los escudos al pasar
            shields.removeAll { $0.minY < b.maxY && aliveRectsIntersect($0) }
            if b.maxY >= Self.invasionLine {
                lives = 0
                gameOver()
            }
        }
    }

    private func aliveRectsIntersect(_ rect: CGRect) -> Bool {
        for r in 0..<Self.rows {
            for c in 0..<Self.columns where alive[r][c] {
                if alienRect(row: r, column: c).intersects(rect) { return true }
            }
        }
        return false
    }

    func alienRect(row: Int, column: Int) -> CGRect {
        let p = alienCenter(row: row, column: column)
        return CGRect(x: p.x - Self.alienWidth / 2, y: p.y - Self.alienHeight / 2, width: Self.alienWidth, height: Self.alienHeight)
    }

    private func moveShots(_ dt: Double) {
        shots = shots.map { CGPoint(x: $0.x, y: $0.y - 520 * CGFloat(dt)) }.filter { $0.y > -10 }
        let enemySpeed = 170 + CGFloat(min(wave, 10)) * 12
        enemyShots = enemyShots.map { CGPoint(x: $0.x, y: $0.y + enemySpeed * CGFloat(dt)) }.filter { $0.y < Self.height + 10 }
    }

    private func enemyFire(_ dt: Double) {
        enemyFireTimer -= dt
        guard enemyFireTimer <= 0 else { return }
        enemyFireTimer = max(0.3, 1.15 - Double(wave) * 0.08) * Double.random(in: 0.6...1.4, using: &rng)
        let columns = (0..<Self.columns).filter { c in (0..<Self.rows).contains { alive[$0][c] } }
        guard let c = columns.randomElement(using: &rng),
              let r = (0..<Self.rows).last(where: { alive[$0][c] }) else { return }
        let p = alienCenter(row: r, column: c)
        enemyShots.append(CGPoint(x: p.x, y: p.y + Self.alienHeight / 2))
    }

    private func updateSaucer(_ dt: Double) {
        if var s = saucer {
            s.x += s.direction * 90 * CGFloat(dt)
            saucer = (s.x < -40 || s.x > Self.width + 40) ? nil : s
        } else if time >= nextSaucer {
            let fromLeft = Bool.random(using: &rng)
            saucer = (fromLeft ? -30 : Self.width + 30, fromLeft ? 1 : -1, [50, 100, 150, 200, 300].randomElement(using: &rng) ?? 100)
            Sonido.play(.platillo)
            nextSaucer = time + Double.random(in: 18...28, using: &rng)
        }
    }

    private func checkHits() {
        // Tus disparos
        var remainingShots: [CGPoint] = []
        shotLoop: for shot in shots {
            let shotRect = CGRect(x: shot.x - 1.5, y: shot.y - 6, width: 3, height: 12)
            if let i = shields.firstIndex(where: { $0.intersects(shotRect) }) {
                fx.estallido(en: CGPoint(x: shields[i].midX, y: shields[i].midY), color: Arcade.green, cantidad: 3, velocidad: 70, lado: 3, vida: 0.3)
                shields.remove(at: i)
                continue
            }
            for r in 0..<Self.rows {
                for c in 0..<Self.columns where alive[r][c] {
                    if alienRect(row: r, column: c).intersects(shotRect) {
                        alive[r][c] = false
                        let p = alienCenter(row: r, column: c)
                        let pts = Self.points(row: r) * (1 + (wave - 1) / 3)
                        score += pts
                        explosions.append((p, time, Self.rowColor(r), false))
                        Haptics.hit()
                        // Mientras menos quedan, más agudo.
                        Sonido.play(.explosion, notas: 10 - aliveCount / 4, volumen: 0.7)
                        fx.estallido(en: p, color: Self.rowColor(r), cantidad: 12, velocidad: 150)
                        if aliveCount == 0 {
                            waveClearAt = time + 1.8
                            banner = ("¡Oleada superada!", time + 1.8)
                            enemyShots = []
                            Haptics.success()
                            Sonido.play(.nivel)
                            Impacto.golpe(.medio, color: Arcade.green)
                        }
                        continue shotLoop
                    }
                }
            }
            if let s = saucer, abs(shot.x - s.x) < 20, abs(shot.y - 40) < 10 {
                score += s.value
                explosions.append((CGPoint(x: s.x, y: 40), time, Arcade.magenta, true))
                popups.append(("+\(s.value)", CGPoint(x: s.x, y: 40), time))
                saucer = nil
                Haptics.success()
                Sonido.play(.moneda)
                Sonido.play(.explosion)
                Impacto.golpe(.medio)
                fx.estallido(en: CGPoint(x: s.x, y: 40), color: Arcade.magenta, cantidad: 30, velocidad: 230, lado: 5, vida: 0.7)
                continue
            }
            remainingShots.append(shot)
        }
        shots = remainingShots

        // Disparos enemigos
        var remainingEnemy: [CGPoint] = []
        let shipRect = CGRect(x: shipX - 15, y: Self.shipY - 10, width: 30, height: 20)
        for shot in enemyShots {
            let shotRect = CGRect(x: shot.x - 2, y: shot.y - 6, width: 4, height: 12)
            if let i = shields.firstIndex(where: { $0.intersects(shotRect) }) {
                fx.estallido(en: CGPoint(x: shields[i].midX, y: shields[i].midY), color: Arcade.green, cantidad: 3, velocidad: 70, lado: 3, vida: 0.3)
                shields.remove(at: i)
                continue
            }
            if respawnAt == nil, time >= invulnerableUntil, shipRect.intersects(shotRect) {
                shipHit()
                continue
            }
            remainingEnemy.append(shot)
        }
        enemyShots = remainingEnemy
    }

    private func shipHit() {
        lives -= 1
        explosions.append((CGPoint(x: shipX, y: Self.shipY), time, shipColor, true))
        Haptics.thud()
        Sonido.play(.explosionGrande)
        Impacto.golpe(.fuerte, color: Arcade.red)
        fx.estallido(en: CGPoint(x: shipX, y: Self.shipY), color: shipColor, cantidad: 36, velocidad: 260, lado: 5, vida: 0.9)
        enemyShots = []
        if lives <= 0 {
            gameOver()
        } else {
            respawnAt = time + 1.2
            banner = (lives == 1 ? "¡Última nave!" : "Te quedan \(lives) naves", time + 1.2)
        }
    }

    private func gameOver() {
        guard !isOver else { return }
        isOver = true
        banner = ("Fin del juego", .infinity)
        Haptics.error()
        Sonido.play(.derrota)
    }

    /// Solo para pruebas.
    func load(alive: [[Bool]], formation: CGPoint, shots: [CGPoint] = [], enemyShots: [CGPoint] = []) {
        self.alive = alive
        self.formation = formation
        self.shots = shots
        self.enemyShots = enemyShots
        self.shields = []
        self.enemyFireTimer = 100
    }

    /// Solo para pruebas: procesa choques sin mover nada.
    func resolveHits() { checkHits() }

    // MARK: Dibujo

    static func rowColor(_ row: Int) -> Color {
        switch row {
        case 0: Arcade.magenta
        case 1, 2: Arcade.cyan
        default: Arcade.green
        }
    }

    func draw(_ ctx: GraphicsContext) {
        let full = CGRect(origin: .zero, size: fieldSize)
        ctx.fill(Path(full), with: .color(.black))
        SoloArcadeDraw.starfield(ctx, size: fieldSize, count: 70, seed: 42, time: time, speed: 14)

        // Línea de invasión
        var line = Path()
        line.move(to: CGPoint(x: 0, y: Self.invasionLine + 8))
        line.addLine(to: CGPoint(x: Self.width, y: Self.invasionLine + 8))
        ctx.stroke(line, with: .color(Arcade.darkRed), style: StrokeStyle(lineWidth: 2, dash: [4, 6]))

        // Escudos
        var shieldPath = Path()
        for s in shields { shieldPath.addRect(s) }
        ctx.fill(shieldPath, with: .color(Arcade.green))

        // Enemigos
        let frame = Int(time * 2.5) % 2
        for r in 0..<Self.rows {
            for c in 0..<Self.columns where alive[r][c] {
                drawAlien(ctx, row: r, center: alienCenter(row: r, column: c), frame: frame)
            }
        }

        // Platillo
        if let s = saucer {
            let body = Path(ellipseIn: CGRect(x: s.x - 20, y: 34, width: 40, height: 12))
            ctx.fill(body, with: .color(Arcade.magenta))
            ctx.fill(Path(ellipseIn: CGRect(x: s.x - 9, y: 26, width: 18, height: 14)), with: .color(Arcade.cyan))
            for k in 0..<3 {
                let on = (Int(time * 8) + k) % 3 == 0
                ctx.fill(Path(ellipseIn: CGRect(x: s.x - 12 + CGFloat(k) * 10, y: 39, width: 4, height: 4)), with: .color(on ? .white : Arcade.yellow))
            }
        }

        // Disparos
        for shot in shots {
            ctx.fill(Path(CGRect(x: shot.x - 1.5, y: shot.y - 7, width: 3, height: 14)), with: .color(.white))
        }
        for shot in enemyShots {
            var zig = Path()
            let wobble: CGFloat = Int(shot.y / 6).isMultiple(of: 2) ? 2 : -2
            zig.move(to: CGPoint(x: shot.x, y: shot.y - 7))
            zig.addLine(to: CGPoint(x: shot.x + wobble, y: shot.y - 2))
            zig.addLine(to: CGPoint(x: shot.x - wobble, y: shot.y + 2))
            zig.addLine(to: CGPoint(x: shot.x, y: shot.y + 7))
            ctx.stroke(zig, with: .color(Arcade.yellow), lineWidth: 2.5)
        }

        // Nave
        let blinking = time < invulnerableUntil && Int(time * 10).isMultiple(of: 2)
        if respawnAt == nil, !isOver || lives > 0, !blinking {
            drawShip(ctx, x: shipX)
        }

        // Explosiones
        for e in explosions {
            let age = time - e.born
            let k = CGFloat(age / 0.7)
            let radius: CGFloat = (e.big ? 34 : 18) * (0.3 + k)
            for i in 0..<10 {
                let a = Double(i) / 10 * 2 * .pi
                let p = CGPoint(x: e.position.x + CGFloat(cos(a)) * radius, y: e.position.y + CGFloat(sin(a)) * radius)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(e.color))
            }
            if k < 0.4 { ctx.fill(Path(ellipseIn: CGRect(x: e.position.x - radius * 0.4, y: e.position.y - radius * 0.4, width: radius * 0.8, height: radius * 0.8)), with: .color(.white)) }
        }

    }

    func drawText(_ ctx: GraphicsContext) {
        for p in popups {
            let age = time - p.born
            ctx.draw(
                Text(p.text).font(Arcade.font(16)).foregroundStyle(Arcade.magenta),
                at: CGPoint(x: p.position.x, y: p.position.y - CGFloat(age) * 24)
            )
        }

        if let banner, time < banner.until {
            SoloArcadeDraw.banner(
                ctx, at: CGPoint(x: Self.width / 2, y: Self.height * 0.55),
                title: banner.text, size: 30,
                color: isOver ? Arcade.red : Theme.accent
            )
        }
    }

    private func drawShip(_ ctx: GraphicsContext, x: CGFloat) {
        let y = Self.shipY
        var hull = Path()
        hull.move(to: CGPoint(x: x, y: y - 16))
        hull.addLine(to: CGPoint(x: x + 6, y: y - 4))
        hull.addLine(to: CGPoint(x: x + 16, y: y + 6))
        hull.addLine(to: CGPoint(x: x + 16, y: y + 10))
        hull.addLine(to: CGPoint(x: x - 16, y: y + 10))
        hull.addLine(to: CGPoint(x: x - 16, y: y + 6))
        hull.addLine(to: CGPoint(x: x - 6, y: y - 4))
        hull.closeSubpath()
        // Llama del motor
        let flame = 6 + 4 * CGFloat(abs(sin(time * 30)))
        var fire = Path()
        fire.move(to: CGPoint(x: x - 5, y: y + 10))
        fire.addLine(to: CGPoint(x: x, y: y + 10 + flame))
        fire.addLine(to: CGPoint(x: x + 5, y: y + 10))
        ctx.fill(fire, with: .color(Arcade.orange))
        ctx.fill(hull, with: .color(shipColor))
        ctx.fill(Path(ellipseIn: CGRect(x: x - 3.5, y: y - 8, width: 7, height: 9)), with: .color(.white.opacity(0.9)))
    }

    /// Tres diseños originales de enemigo según la fila.
    private func drawAlien(_ ctx: GraphicsContext, row: Int, center p: CGPoint, frame: Int) {
        let color = Self.rowColor(row)
        let w = Self.alienWidth, h = Self.alienHeight
        switch row {
        case 0:
            // Medusa: cúpula con tentáculos ondulantes
            var dome = Path()
            dome.addArc(center: CGPoint(x: p.x, y: p.y + 1), radius: w * 0.42, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            dome.closeSubpath()
            ctx.fill(dome, with: .color(color))
            for k in 0..<4 {
                let x = p.x - w * 0.3 + CGFloat(k) * w * 0.2
                var t = Path()
                t.move(to: CGPoint(x: x, y: p.y + 1))
                let sway: CGFloat = (k + frame).isMultiple(of: 2) ? 2.5 : -2.5
                t.addQuadCurve(to: CGPoint(x: x + sway, y: p.y + h * 0.5), control: CGPoint(x: x - sway, y: p.y + h * 0.3))
                ctx.stroke(t, with: .color(color), lineWidth: 2)
            }
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 4, height: 4)), with: .color(.white))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x + 1, y: p.y - 5, width: 4, height: 4)), with: .color(.white))
        case 1, 2:
            // Rombo con alas que aletean y un ojo central
            var body = Path()
            body.move(to: CGPoint(x: p.x, y: p.y - h * 0.5))
            body.addLine(to: CGPoint(x: p.x + w * 0.28, y: p.y))
            body.addLine(to: CGPoint(x: p.x, y: p.y + h * 0.5))
            body.addLine(to: CGPoint(x: p.x - w * 0.28, y: p.y))
            body.closeSubpath()
            let flap: CGFloat = frame == 0 ? -4 : 3
            var wings = Path()
            wings.move(to: CGPoint(x: p.x - w * 0.2, y: p.y))
            wings.addLine(to: CGPoint(x: p.x - w * 0.5, y: p.y + flap))
            wings.addLine(to: CGPoint(x: p.x - w * 0.25, y: p.y + 5))
            wings.move(to: CGPoint(x: p.x + w * 0.2, y: p.y))
            wings.addLine(to: CGPoint(x: p.x + w * 0.5, y: p.y + flap))
            wings.addLine(to: CGPoint(x: p.x + w * 0.25, y: p.y + 5))
            ctx.stroke(wings, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .square, lineJoin: .miter))
            ctx.fill(body, with: .color(color))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(.white))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.2, y: p.y - 1.2, width: 2.4, height: 2.4)), with: .color(.black))
        default:
            // Bichito redondo con antenas y patitas
            let body = Path(CGRect(x: p.x - w * 0.36, y: p.y - h * 0.32, width: w * 0.72, height: h * 0.62))
            ctx.fill(body, with: .color(color))
            var antennas = Path()
            antennas.move(to: CGPoint(x: p.x - 4, y: p.y - h * 0.3))
            antennas.addLine(to: CGPoint(x: p.x - 7, y: p.y - h * 0.55))
            antennas.move(to: CGPoint(x: p.x + 4, y: p.y - h * 0.3))
            antennas.addLine(to: CGPoint(x: p.x + 7, y: p.y - h * 0.55))
            ctx.stroke(antennas, with: .color(color), lineWidth: 1.5)
            var legs = Path()
            let spread: CGFloat = frame == 0 ? 3 : 1
            for s: CGFloat in [-1, 1] {
                legs.move(to: CGPoint(x: p.x + s * 4, y: p.y + h * 0.28))
                legs.addLine(to: CGPoint(x: p.x + s * (6 + spread), y: p.y + h * 0.52))
            }
            ctx.stroke(legs, with: .color(color), lineWidth: 2)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 3, width: 4.5, height: 4.5)), with: .color(.black))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x + 1.5, y: p.y - 3, width: 4.5, height: 4.5)), with: .color(.black))
        }
    }
}
