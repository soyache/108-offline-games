import SwiftUI

enum LaberintoDir: CaseIterable {
    case up, left, down, right

    var dx: Int {
        switch self {
        case .left: -1
        case .right: 1
        default: 0
        }
    }

    var dy: Int {
        switch self {
        case .up: -1
        case .down: 1
        default: 0
        }
    }

    var opposite: LaberintoDir {
        switch self {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }

    /// Ángulo en pantalla (y hacia abajo).
    var angle: Double {
        switch self {
        case .right: 0
        case .down: .pi / 2
        case .left: .pi
        case .up: -.pi / 2
        }
    }
}

struct LaberintoTile: Hashable {
    var col: Int
    var row: Int
    init(_ col: Int, _ row: Int) {
        self.col = col
        self.row = row
    }
}

/// Algo que se mueve por los pasillos. Posición en casillas: el centro de (c, f) es (c + 0.5, f + 0.5).
struct LaberintoActor {
    var x: Double
    var y: Double
    var dir: LaberintoDir?

    var tile: LaberintoTile { LaberintoTile(Int(floor(x)), Int(floor(y))) }
}

struct LaberintoGhost {
    enum State { case house, leaving, active, eaten, entering }

    let index: Int
    var actor: LaberintoActor
    var state: State
    var frightened = false
    var releaseAt: Double

    var color: Color {
        switch index {
        case 0: Arcade.red
        case 1: Arcade.magenta
        case 2: Arcade.cyan
        default: Arcade.orange
        }
    }
}

/// Motor de Laberinto: recorre los pasillos comiendo puntos mientras cuatro fantasmas te persiguen.
/// Las pastillas grandes asustan a los fantasmas y te dejan comértelos un rato.
@MainActor
final class LaberintoEngine: SoloArcadeEngine {
    /// Mapa original. `#` pared, `.` punto, `o` pastilla, `-` puerta de la casa, `G` casa, `P` salida, espacio = vacío.
    nonisolated static let map: [String] = [
        "###################",
        "#o.......#.......o#",
        "#.##.###.#.###.##.#",
        "#.##.#.......#.##.#",
        "#....#.#####.#....#",
        "####.#...#...#.####",
        "   #.###.#.###.#   ",
        "####.#.......#.####",
        ".......##-##.......",
        "####.###GGG###.####",
        "   #.#########.#   ",
        "####.#########.####",
        "#........#........#",
        "#.##.###.#.###.##.#",
        "#o.#.....#.....#.o#",
        "##.#.#.#####.#.#.##",
        "#....#...P...#....#",
        "#.####.##.##.####.#",
        "#.................#",
        "###################",
    ]
    nonisolated static let tileSize: CGFloat = 24
    nonisolated static let startLives = 3
    nonisolated static let dotPoints = 10
    nonisolated static let powerPoints = 50
    nonisolated static let door = LaberintoTile(9, 8)
    nonisolated static let doorExit = LaberintoTile(9, 7)
    nonisolated static let houseCenter = LaberintoTile(9, 9)

    let columns: Int
    let rows: Int
    let fieldSize: CGSize
    let playerColor: Color

    private let grid: [[Character]]
    private let startTile: LaberintoTile
    private let allDots: Set<LaberintoTile>
    private let allPowers: Set<LaberintoTile>

    private(set) var dots: Set<LaberintoTile>
    private(set) var powers: Set<LaberintoTile>
    private(set) var player: LaberintoActor
    private(set) var ghosts: [LaberintoGhost] = []
    private var desired: LaberintoDir? = .left
    private(set) var score = 0
    private(set) var lives = LaberintoEngine.startLives
    private(set) var level = 1
    private(set) var isOver = false

    let fx = Chispas()
    private var dotTone = false
    private var rng: SoloArcadeRandom
    private var time = 0.0
    private var readyUntil = 1.8
    private var freezeUntil = 0.0
    private var frightUntil = 0.0
    private var combo = 0
    private var modeIndex = 0
    private var modeTimer = 0.0
    private(set) var dyingSince: Double?
    private(set) var levelClearAt: Double?
    private var mouthPhase = 0.0
    private var popups: [(text: String, position: CGPoint, born: Double)] = []
    private var banner: (text: String, until: Double)?
    private var wallFill = Path()
    private var wallEdges = Path()

    /// Dispersión / persecución alternadas (segundos). La última dura para siempre.
    private static let modes: [(chase: Bool, duration: Double)] = [
        (false, 7), (true, 20), (false, 7), (true, 20), (false, 5), (true, .infinity),
    ]

    init(playerColor: Color = Arcade.yellow, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        self.playerColor = playerColor
        rng = SoloArcadeRandom(seed: seed)
        let grid = Self.map.map { Array($0) }
        self.grid = grid
        rows = grid.count
        columns = grid.first?.count ?? 0
        fieldSize = CGSize(width: CGFloat(columns) * Self.tileSize, height: CGFloat(rows) * Self.tileSize)

        var dots = Set<LaberintoTile>(), powers = Set<LaberintoTile>()
        var start = LaberintoTile(9, 16)
        for (r, line) in grid.enumerated() {
            for (c, ch) in line.enumerated() {
                switch ch {
                case ".": dots.insert(LaberintoTile(c, r))
                case "o": powers.insert(LaberintoTile(c, r))
                case "P": start = LaberintoTile(c, r)
                default: break
                }
            }
        }
        allDots = dots
        allPowers = powers
        self.dots = dots
        self.powers = powers
        startTile = start
        player = LaberintoActor(x: Double(start.col) + 0.5, y: Double(start.row) + 0.5, dir: nil)
        resetActors()
        buildWalls()
        banner = ("¡Listo!", readyUntil)
    }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Vidas", value: "\(lives)", symbol: "heart.fill"),
            SoloArcadeHUDItem(title: "Nivel", value: "\(level)"),
        ]
    }

    // MARK: Mapa

    func char(_ col: Int, _ row: Int) -> Character {
        guard row >= 0, row < rows, columns > 0 else { return "#" }
        let c = ((col % columns) + columns) % columns
        return grid[row][c]
    }

    func isWall(_ col: Int, _ row: Int) -> Bool {
        let ch = char(col, row)
        return ch == "#" || ch == " "
    }

    /// ¿Puede entrar a esa casilla? La puerta y la casa solo para fantasmas que entran o salen.
    func canEnter(_ col: Int, _ row: Int, ghostInside: Bool = false) -> Bool {
        let ch = char(col, row)
        switch ch {
        case "#", " ": return false
        case "-", "G": return ghostInside
        default: return true
        }
    }

    private func resetActors() {
        player = LaberintoActor(x: Double(startTile.col) + 0.5, y: Double(startTile.row) + 0.5, dir: nil)
        desired = .left
        let hx = Double(Self.houseCenter.col) + 0.5, hy = Double(Self.houseCenter.row) + 0.5
        ghosts = [
            LaberintoGhost(index: 0, actor: LaberintoActor(x: Double(Self.doorExit.col) + 0.5, y: Double(Self.doorExit.row) + 0.5, dir: .left), state: .active, releaseAt: 0),
            LaberintoGhost(index: 1, actor: LaberintoActor(x: hx, y: hy, dir: .up), state: .house, releaseAt: time + 1.5),
            LaberintoGhost(index: 2, actor: LaberintoActor(x: hx - 1, y: hy, dir: .up), state: .house, releaseAt: time + max(2, 5 - Double(level) * 0.5)),
            LaberintoGhost(index: 3, actor: LaberintoActor(x: hx + 1, y: hy, dir: .up), state: .house, releaseAt: time + max(3, 9 - Double(level))),
        ]
        frightUntil = 0
        modeIndex = 0
        modeTimer = 0
    }

    // MARK: Controles

    func steer(_ dir: LaberintoDir) {
        desired = dir
        if let current = player.dir, current == dir.opposite {
            player.dir = dir
        }
    }

    func press(_ button: SoloArcadeButton) {
        switch button {
        case .up: steer(.up)
        case .down: steer(.down)
        case .left: steer(.left)
        case .right: steer(.right)
        default: break
        }
    }

    func fieldSwipe(_ direction: SoloArcadeButton) { press(direction) }

    // MARK: Velocidades (casillas por segundo)

    private var levelFactor: Double { min(1.3, 1 + Double(level - 1) * 0.05) }
    private var playerSpeed: Double { 4.4 * levelFactor }
    private var frightDuration: Double { max(1.5, 7 - Double(level - 1) * 0.7) }

    private func ghostSpeed(_ g: LaberintoGhost) -> Double {
        switch g.state {
        case .eaten: return 9
        case .leaving, .entering, .house: return 3
        case .active:
            if g.frightened { return 2.4 }
            let tile = g.actor.tile
            let inTunnel = tile.row == 8 && (tile.col < 5 || tile.col > 13)
            return 4.1 * levelFactor * (inTunnel ? 0.55 : 1)
        }
    }

    // MARK: Ciclo

    func update(dt: Double) {
        time += dt
        guard !isOver else { return }
        popups.removeAll { time - $0.born > 1 }

        if let dyingSince {
            if time - dyingSince > 1.7 {
                self.dyingSince = nil
                lives -= 1
                if lives <= 0 {
                    isOver = true
                    banner = ("Fin del juego", .infinity)
                    Haptics.error()
                    Sonido.play(.derrota)
                } else {
                    resetActors()
                    readyUntil = time + 1.5
                    banner = ("¡Listo!", readyUntil)
                }
            }
            return
        }
        if let levelClearAt {
            if time >= levelClearAt {
                self.levelClearAt = nil
                level += 1
                dots = allDots
                powers = allPowers
                resetActors()
                readyUntil = time + 1.6
                banner = ("Nivel \(level)", readyUntil)
            }
            return
        }
        guard time >= readyUntil, time >= freezeUntil else { return }

        // Modo dispersión / persecución (se detiene mientras están asustados)
        let anyFrightened = ghosts.contains { $0.frightened }
        if !anyFrightened {
            modeTimer += dt
            if modeTimer >= Self.modes[modeIndex].duration, modeIndex < Self.modes.count - 1 {
                modeTimer = 0
                modeIndex += 1
                for i in ghosts.indices where ghosts[i].state == .active {
                    if let d = ghosts[i].actor.dir { ghosts[i].actor.dir = d.opposite }
                }
            }
        }
        if anyFrightened, time >= frightUntil {
            for i in ghosts.indices { ghosts[i].frightened = false }
        }

        // Jugador
        let before = player
        move(&player, distance: playerSpeed * dt) { col, row, current in
            if let want = self.desired, self.canEnter(col + want.dx, row + want.dy) { return want }
            if let current, self.canEnter(col + current.dx, row + current.dy) { return current }
            return nil
        }
        if player.x != before.x || player.y != before.y {
            mouthPhase += dt * 14
        }
        eat()
        // Con el último punto ya ganaste el nivel: nadie te atrapa en ese mismo instante.
        if levelClearAt != nil { return }

        // Fantasmas
        for i in ghosts.indices { updateGhost(i, dt: dt) }
        checkCollisions()
    }

    private var playerPoint: CGPoint {
        CGPoint(x: CGFloat(player.x) * Self.tileSize, y: CGFloat(player.y) * Self.tileSize)
    }

    private func eat() {
        let t = player.tile
        if dots.remove(t) != nil {
            score += Self.dotPoints
            // Dos tonos alternados al comer.
            dotTone.toggle()
            Sonido.play(.comer, notas: dotTone ? 0 : 5, volumen: 0.45)
        } else if powers.remove(t) != nil {
            score += Self.powerPoints
            frightUntil = time + frightDuration
            combo = 0
            for i in ghosts.indices where ghosts[i].state != .eaten && ghosts[i].state != .entering {
                ghosts[i].frightened = true
                if ghosts[i].state == .active, let d = ghosts[i].actor.dir {
                    ghosts[i].actor.dir = d.opposite
                }
            }
            Haptics.hit()
            Sonido.play(.poder)
            Impacto.golpe(.leve, color: Arcade.blue)
            fx.estallido(en: playerPoint, color: Arcade.yellow, cantidad: 18, velocidad: 130)
        }
        if dots.isEmpty && powers.isEmpty {
            levelClearAt = time + 2.2
            banner = ("¡Laberinto limpio!", time + 2.2)
            Haptics.success()
            Sonido.play(.nivel)
            Impacto.golpe(.medio, color: Arcade.green)
        }
    }

    private func updateGhost(_ i: Int, dt: Double) {
        var g = ghosts[i]
        let speed = ghostSpeed(g) * dt
        let exitX = Double(Self.doorExit.col) + 0.5, exitY = Double(Self.doorExit.row) + 0.5
        let homeY = Double(Self.houseCenter.row) + 0.5

        switch g.state {
        case .house:
            if time >= g.releaseAt { g.state = .leaving }
        case .leaving:
            // Primero al centro de la casa, luego arriba por la puerta.
            if abs(g.actor.x - exitX) > 0.001 {
                let d = exitX - g.actor.x
                g.actor.x += max(-speed, min(speed, d))
            } else {
                g.actor.y -= speed
                if g.actor.y <= exitY {
                    g.actor.y = exitY
                    g.state = .active
                    g.actor.dir = Bool.random(using: &rng) ? .left : .right
                }
            }
        case .entering:
            g.actor.x = exitX
            g.actor.y += speed
            if g.actor.y >= homeY {
                g.actor.y = homeY
                g.frightened = false
                g.state = .leaving
            }
        case .active, .eaten:
            var arrivedHome = false
            let target = targetTile(for: g)
            let state = g.state
            let frightened = g.frightened && state == .active
            move(&g.actor, distance: speed) { col, row, current in
                if state == .eaten, col == Self.doorExit.col, row == Self.doorExit.row {
                    arrivedHome = true
                    return nil
                }
                var options = LaberintoDir.allCases.filter { self.canEnter(col + $0.dx, row + $0.dy) }
                if let current, options.count > 1 {
                    options.removeAll { $0 == current.opposite }
                }
                if options.isEmpty { return current?.opposite }
                if frightened {
                    return options.randomElement(using: &self.rng)
                }
                return options.min { a, b in
                    self.distance2(LaberintoTile(col + a.dx, row + a.dy), target) < self.distance2(LaberintoTile(col + b.dx, row + b.dy), target)
                }
            }
            if arrivedHome {
                g.state = .entering
                g.actor.x = exitX
                g.actor.y = exitY
            }
        }
        ghosts[i] = g
    }

    private func distance2(_ a: LaberintoTile, _ b: LaberintoTile) -> Int {
        let dx = a.col - b.col, dy = a.row - b.row
        return dx * dx + dy * dy
    }

    /// A dónde quiere ir cada fantasma (cada uno con su personalidad).
    func targetTile(for g: LaberintoGhost) -> LaberintoTile {
        if g.state == .eaten { return Self.doorExit }
        let chase = Self.modes[modeIndex].chase
        let corners = [LaberintoTile(columns - 2, -2), LaberintoTile(1, -2), LaberintoTile(columns - 1, rows + 1), LaberintoTile(0, rows + 1)]
        guard chase else { return corners[g.index % 4] }
        let p = player.tile
        let d = player.dir ?? desired ?? .left
        switch g.index {
        case 0:
            // Rojo: va directo hacia ti.
            return p
        case 1:
            // Rosa: intenta adelantarse 4 casillas.
            return LaberintoTile(p.col + d.dx * 4, p.row + d.dy * 4)
        case 2:
            // Cian: te encierra junto con el rojo.
            let ahead = LaberintoTile(p.col + d.dx * 2, p.row + d.dy * 2)
            let red = ghosts.first?.actor.tile ?? p
            return LaberintoTile(2 * ahead.col - red.col, 2 * ahead.row - red.row)
        default:
            // Naranja: te sigue de lejos y huye cuando está cerca.
            let me = g.actor.tile
            return distance2(me, p) > 64 ? p : corners[3]
        }
    }

    private func checkCollisions() {
        for i in ghosts.indices {
            let g = ghosts[i]
            guard g.state == .active || g.state == .leaving else { continue }
            var dx = abs(g.actor.x - player.x)
            if dx > Double(columns) / 2 { dx = Double(columns) - dx }
            let dy = abs(g.actor.y - player.y)
            guard dx * dx + dy * dy < 0.36 else { continue }
            if g.frightened {
                let points = 200 * (1 << min(combo, 3))
                combo += 1
                score += points
                ghosts[i].frightened = false
                ghosts[i].state = .eaten
                freezeUntil = time + 0.5
                popups.append(("\(points)", CGPoint(x: g.actor.x * Double(Self.tileSize), y: g.actor.y * Double(Self.tileSize)), time))
                Haptics.success()
                Sonido.play(.captura, notas: min(combo - 1, 3) * 4)
                Impacto.golpe(.leve)
                fx.estallido(en: playerPoint, color: Arcade.blue, cantidad: 24, velocidad: 170)
                fx.onda(en: playerPoint, color: .white, radio: 34)
            } else {
                dyingSince = time
                Haptics.thud()
                Sonido.play(.choque)
                Impacto.golpe(.fuerte, color: Arcade.red)
                fx.estallido(en: playerPoint, color: playerColor, cantidad: 30, velocidad: 170, vida: 1)
                return
            }
        }
    }

    // MARK: Movimiento por la cuadrícula

    /// Avanza `distance` casillas. En cada centro de casilla `decide` elige la dirección (o `nil` para detenerse).
    func move(_ a: inout LaberintoActor, distance: Double, decide: (Int, Int, LaberintoDir?) -> LaberintoDir?) {
        var remaining = distance
        var guardCount = 0
        while remaining > 1e-9, guardCount < 12 {
            guardCount += 1
            let col = Int(floor(a.x)), row = Int(floor(a.y))
            let cx = Double(col) + 0.5, cy = Double(row) + 0.5
            if abs(a.x - cx) < 1e-6, abs(a.y - cy) < 1e-6 {
                a.x = cx
                a.y = cy
                a.dir = decide(col, row, a.dir)
                guard let d = a.dir else { return }
                let step = min(remaining, 1.0)
                a.x += Double(d.dx) * step
                a.y += Double(d.dy) * step
                remaining -= step
            } else {
                guard let d = a.dir else {
                    a.x = cx
                    a.y = cy
                    continue
                }
                let toward = d.dx != 0 ? (cx - a.x) * Double(d.dx) : (cy - a.y) * Double(d.dy)
                let toNext = toward > 1e-9 ? toward : toward + 1
                if toNext <= remaining {
                    a.x += Double(d.dx) * toNext
                    a.y += Double(d.dy) * toNext
                    a.x = (a.x - 0.5).rounded() + 0.5
                    a.y = (a.y - 0.5).rounded() + 0.5
                    remaining -= toNext
                } else {
                    a.x += Double(d.dx) * remaining
                    a.y += Double(d.dy) * remaining
                    remaining = 0
                }
            }
            let w = Double(columns)
            if a.x < 0 { a.x += w }
            if a.x >= w { a.x -= w }
        }
    }

    /// Solo para pruebas.
    func load(player: LaberintoActor, desired: LaberintoDir?) {
        self.player = player
        self.desired = desired
        readyUntil = 0
        freezeUntil = 0
    }

    /// Solo para pruebas: queda un único punto, bajo el jugador, con un fantasma encima.
    func loadLastDot() {
        dots = [player.tile]
        powers = []
        readyUntil = 0
        ghosts[0].state = .active
        ghosts[0].actor = player
    }

    /// Solo para pruebas: deja a los fantasmas encerrados para que no estorben.
    func parkGhosts() {
        for i in ghosts.indices {
            ghosts[i].state = .house
            ghosts[i].releaseAt = .infinity
            ghosts[i].actor = LaberintoActor(x: 9.5, y: 9.5, dir: nil)
        }
    }

    // MARK: Dibujo

    private func buildWalls() {
        let s = Self.tileSize
        var fill = Path(), edges = Path()
        for r in 0..<rows {
            for c in 0..<columns where char(c, r) == "#" {
                let rect = CGRect(x: CGFloat(c) * s, y: CGFloat(r) * s, width: s, height: s)
                fill.addRect(rect)
                let inset: CGFloat = 5
                // Borde de neón en cada lado que da a un pasillo.
                // Cada tramo se recorta en las esquinas salientes y se alarga en las entrantes.
                func trim(_ along: (Int, Int), _ diagonal: (Int, Int)) -> CGFloat {
                    let a = (c + along.0, r + along.1), d = (c + diagonal.0, r + diagonal.1)
                    func wall(_ t: (Int, Int)) -> Bool {
                        t.0 >= 0 && t.0 < columns && t.1 >= 0 && t.1 < rows && isWall(t.0, t.1)
                    }
                    if !wall(a) { return (a.0 < 0 || a.0 >= columns || a.1 < 0 || a.1 >= rows) ? 0 : inset }
                    return wall(d) ? -inset : 0
                }
                for side in [-1, 1] where r + side >= 0 && r + side < rows && !isWall(c, r + side) {
                    let y = side < 0 ? rect.minY + inset : rect.maxY - inset
                    edges.move(to: CGPoint(x: rect.minX + trim((-1, 0), (-1, side)), y: y))
                    edges.addLine(to: CGPoint(x: rect.maxX - trim((1, 0), (1, side)), y: y))
                }
                for side in [-1, 1] where c + side >= 0 && c + side < columns && !isWall(c + side, r) {
                    let x = side < 0 ? rect.minX + inset : rect.maxX - inset
                    edges.move(to: CGPoint(x: x, y: rect.minY + trim((0, -1), (side, -1))))
                    edges.addLine(to: CGPoint(x: x, y: rect.maxY - trim((0, 1), (side, 1))))
                }
            }
        }
        wallFill = fill
        wallEdges = edges
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: CGFloat(x) * Self.tileSize, y: CGFloat(y) * Self.tileSize)
    }

    func draw(_ ctx: GraphicsContext) {
        let s = Self.tileSize
        ctx.fill(Path(CGRect(origin: .zero, size: fieldSize)), with: .color(.black))

        // Paredes
        let flashing = levelClearAt != nil && Int(time * 6).isMultiple(of: 2)
        let neon = flashing ? Color.white : Self.levelColor(level, avoiding: playerColor)
        ctx.fill(wallFill, with: .color(.black))
        ctx.drawLayer { layer in
            layer.stroke(wallEdges, with: .color(neon), style: StrokeStyle(lineWidth: 4, lineCap: .square))
        }
        // Puerta
        let doorRect = CGRect(x: CGFloat(Self.door.col) * s, y: CGFloat(Self.door.row) * s + s * 0.42, width: s, height: s * 0.16)
        ctx.fill(Path(doorRect), with: .color(Arcade.magenta))

        // Puntos
        var dotPath = Path()
        for d in dots {
            let c = point(Double(d.col) + 0.5, Double(d.row) + 0.5)
            dotPath.addRect(CGRect(x: c.x - 2.2, y: c.y - 2.2, width: 4.4, height: 4.4))
        }
        ctx.fill(dotPath, with: .color(Color(hex: 0xFFFFFF)))
        for p in powers where Int(time * 5).isMultiple(of: 2) {
            let c = point(Double(p.col) + 0.5, Double(p.row) + 0.5)
            let r: CGFloat = 7
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: 0xFFFFFF)))
        }

        // Fantasmas
        if levelClearAt == nil {
            for g in ghosts where !(dyingSince != nil && time - (dyingSince ?? 0) > 0.6) {
                drawGhost(ctx, g)
            }
        }

        // Jugador
        drawPlayer(ctx)

    }

    func drawText(_ ctx: GraphicsContext) {
        for p in popups {
            let age = time - p.born
            ctx.draw(
                Text(p.text).font(Arcade.font(17)).foregroundStyle(Arcade.cyan),
                at: CGPoint(x: p.position.x, y: p.position.y - CGFloat(age) * 16)
            )
        }

        if let banner, time < banner.until {
            SoloArcadeDraw.banner(
                ctx, at: point(Double(Self.door.col) + 0.5, 12.5),
                title: banner.text, size: 26,
                color: isOver ? Arcade.red : Theme.accent
            )
        }
    }

    /// Color de las paredes: cambia en cada nivel y nunca se confunde con el del jugador.
    static func levelColor(_ level: Int, avoiding player: Color) -> Color {
        func hue(_ c: Color) -> CGFloat {
            var h: CGFloat = 0
            UIColor(c).getHue(&h, saturation: nil, brightness: nil, alpha: nil)
            return h
        }
        let colors = [Arcade.blue, Arcade.magenta, Arcade.green, Arcade.orange, Arcade.cyan, Arcade.red].filter {
            let d = abs(hue($0) - hue(player))
            return min(d, 1 - d) > 0.08
        }
        return colors[(level - 1) % colors.count]
    }

    private func drawPlayer(_ ctx: GraphicsContext) {
        let c = point(player.x, player.y)
        let r = Self.tileSize * 0.44
        var mouth = 0.08 + 0.26 * abs(sin(mouthPhase))
        var alpha = 1.0
        if let dyingSince {
            let k = min(1, (time - dyingSince) / 1.3)
            mouth = 0.3 + (Double.pi - 0.3) * k
            alpha = 1 - max(0, (time - dyingSince - 1.3) / 0.4)
        }
        let facing = (player.dir ?? desired ?? .left).angle
        var body = Path()
        body.move(to: c)
        let steps = 28
        for k in 0...steps {
            let a = facing + mouth + (2 * Double.pi - 2 * mouth) * Double(k) / Double(steps)
            body.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r))
        }
        body.closeSubpath()
        ctx.drawLayer { layer in
            layer.fill(body, with: .color(playerColor.opacity(alpha)))
        }
        // Ojito
        if dyingSince == nil {
            let eyeAngle = facing - .pi / 2.6
            let e = CGPoint(x: c.x + CGFloat(cos(eyeAngle)) * r * 0.5, y: c.y + CGFloat(sin(eyeAngle)) * r * 0.5)
            ctx.fill(Path(ellipseIn: CGRect(x: e.x - 1.8, y: e.y - 1.8, width: 3.6, height: 3.6)), with: .color(.black))
        }
    }

    private func drawGhost(_ ctx: GraphicsContext, _ g: LaberintoGhost) {
        let bob = g.state == .house ? sin(time * 6 + Double(g.index)) * 0.15 : 0
        let c = point(g.actor.x, g.actor.y + bob)
        let r = Self.tileSize * 0.45
        let remaining = frightUntil - time
        let scared = g.frightened && g.state != .eaten

        if g.state != .eaten && g.state != .entering {
            var body = Path()
            let top = CGPoint(x: c.x, y: c.y - r * 0.1)
            for k in 0...14 {
                let a = Double.pi + Double.pi * Double(k) / 14
                let p = CGPoint(x: top.x + CGFloat(cos(a)) * r, y: top.y + CGFloat(sin(a)) * r)
                if k == 0 { body.move(to: p) } else { body.addLine(to: p) }
            }
            body.addLine(to: CGPoint(x: c.x + r, y: c.y + r * 0.9))
            let waves = 6
            let phase = Int(time * 8) % 2
            for k in 1...waves {
                let x = c.x + r - 2 * r * CGFloat(k) / CGFloat(waves)
                let up = (k + phase).isMultiple(of: 2)
                body.addLine(to: CGPoint(x: x, y: c.y + (up ? r * 0.6 : r * 0.92)))
            }
            body.closeSubpath()

            let flashingWhite = scared && remaining < 2 && Int(time * 6).isMultiple(of: 2)
            let bodyColor = scared ? (flashingWhite ? Color.white : Arcade.blue) : g.color
            ctx.fill(body, with: .color(bodyColor))

            if scared {
                let face = flashingWhite ? Arcade.red : Color(hex: 0xFFFFFF)
                for s: CGFloat in [-1, 1] {
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x + s * r * 0.35 - 2, y: c.y - r * 0.3, width: 4, height: 4)), with: .color(face))
                }
                var zig = Path()
                for k in 0...6 {
                    let x = c.x - r * 0.55 + r * 1.1 * CGFloat(k) / 6
                    let y = c.y + r * 0.3 + (k.isMultiple(of: 2) ? 0 : -3)
                    if k == 0 { zig.move(to: CGPoint(x: x, y: y)) } else { zig.addLine(to: CGPoint(x: x, y: y)) }
                }
                ctx.stroke(zig, with: .color(face), lineWidth: 1.5)
                return
            }
        }

        // Ojos (también los fantasmas comidos regresando a casa)
        let dir = g.actor.dir ?? .down
        for s: CGFloat in [-1, 1] {
            let e = CGPoint(x: c.x + s * r * 0.38, y: c.y - r * 0.2)
            ctx.fill(Path(ellipseIn: CGRect(x: e.x - 4, y: e.y - 5, width: 8, height: 10)), with: .color(.white))
            let pupil = CGPoint(x: e.x + CGFloat(dir.dx) * 2, y: e.y + CGFloat(dir.dy) * 2.5)
            ctx.fill(Path(ellipseIn: CGRect(x: pupil.x - 2.3, y: pupil.y - 2.3, width: 4.6, height: 4.6)), with: .color(Arcade.blue))
        }
    }
}
