import Foundation

/// Dirección en la cuadrícula. `u` a lo largo (hacia el jugador 1), `v` a lo ancho.
enum LightCyclesDir: CaseIterable, Equatable {
    case up, down, left, right

    /// (du, dv)
    var delta: (Int, Int) {
        switch self {
        case .up: (1, 0)
        case .down: (-1, 0)
        case .left: (0, -1)
        case .right: (0, 1)
        }
    }

    var opposite: LightCyclesDir {
        switch self {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }

    /// Giros relativos: seguir, izquierda o derecha (nunca reversa).
    var options: [LightCyclesDir] {
        switch self {
        case .up, .down: [self, .left, .right]
        case .left, .right: [self, .up, .down]
        }
    }
}

struct LightCyclesCell: Hashable {
    var u: Int
    var v: Int

    func moved(_ d: LightCyclesDir) -> LightCyclesCell {
        LightCyclesCell(u: u + d.delta.0, v: v + d.delta.1)
    }
}

/// Una ronda de motos de luz en una cuadrícula. Lógica pura (sin tiempo ni dibujo).
struct LightCyclesBoard: Equatable {
    let length: Int
    let width: Int
    /// Dueño de cada celda (-1 = libre). Índice `u * width + v`.
    private(set) var owner: [Int]
    private(set) var heads: [LightCyclesCell]
    private(set) var dirs: [LightCyclesDir]
    /// Recorrido de cada moto, para dibujar la estela.
    private(set) var paths: [[LightCyclesCell]]
    private(set) var crashed = [false, false]

    init(length: Int, width: Int) {
        self.length = length
        self.width = width
        owner = Array(repeating: -1, count: length * width)
        let v = width / 2
        heads = [LightCyclesCell(u: 2, v: v), LightCyclesCell(u: length - 3, v: v - 1)]
        dirs = [.up, .down]
        paths = heads.map { [$0] }
        for i in 0..<2 { owner[index(heads[i])] = i }
    }

    var isRoundOver: Bool { crashed.contains(true) }

    /// Ganador de la ronda: `nil` si siguen o si chocaron los dos (empate).
    var roundWinner: Int? {
        switch (crashed[0], crashed[1]) {
        case (true, false): 1
        case (false, true): 0
        default: nil
        }
    }

    func inBounds(_ c: LightCyclesCell) -> Bool {
        c.u >= 0 && c.u < length && c.v >= 0 && c.v < width
    }

    func index(_ c: LightCyclesCell) -> Int { c.u * width + c.v }

    func isFree(_ c: LightCyclesCell) -> Bool { inBounds(c) && owner[index(c)] == -1 }

    /// Cambia la dirección si no es reversa.
    mutating func turn(_ i: Int, to d: LightCyclesDir) {
        guard d != dirs[i].opposite else { return }
        dirs[i] = d
    }

    /// Avanza las dos motos un paso a la vez.
    mutating func advance() {
        guard !isRoundOver else { return }
        let next = (0..<2).map { heads[$0].moved(dirs[$0]) }
        var crash = [false, false]
        for i in 0..<2 where !isFree(next[i]) { crash[i] = true }
        if next[0] == next[1] { crash = [true, true] }
        // Cruzarse de frente (intercambiar celdas) también es choque de los dos.
        if next[0] == heads[1] && next[1] == heads[0] { crash = [true, true] }
        for i in 0..<2 where !crash[i] {
            heads[i] = next[i]
            owner[index(next[i])] = i
            paths[i].append(next[i])
        }
        crashed = crash
    }
}

/// La computadora.
enum LightCyclesAI {
    static func choose(board: LightCyclesBoard, me: Int, difficulty: BotDifficulty, using rng: inout some RandomNumberGenerator) -> LightCyclesDir {
        let current = board.dirs[me]
        let safe = current.options.filter { board.isFree(board.heads[me].moved($0)) }
        guard !safe.isEmpty else { return current }
        switch difficulty {
        case .easy:
            // Sigue derecho casi siempre; gira al azar de vez en cuando o si va a chocar.
            if safe.contains(current), Double.random(in: 0..<1, using: &rng) < 0.9 { return current }
            return safe.randomElement(using: &rng)!
        case .medium:
            // Busca el lado con más espacio libre.
            let scored = safe.map { d in (d, reachable(board, from: board.heads[me].moved(d), limit: 160)) }
            let best = scored.map { $0.1 }.max()!
            let top = scored.filter { $0.1 >= best - 2 }.map { $0.0 }
            if top.contains(current), Double.random(in: 0..<1, using: &rng) < 0.7 { return current }
            return top.randomElement(using: &rng)!
        case .hard:
            // Territorio: celdas a las que llego antes que el rival (Voronoi), más espacio propio.
            var best = current
            var bestScore = Int.min
            for d in safe {
                let head = board.heads[me].moved(d)
                let space = reachable(board, from: head, limit: 400)
                let territory = voronoi(board, mine: head, theirs: board.heads[1 - me])
                var score = territory * 3 + min(space, 120)
                if space < 12 { score -= 1000 }
                if d == current { score += 2 }
                if score > bestScore { bestScore = score; best = d }
            }
            return best
        }
    }

    /// Celdas libres alcanzables desde `start` (incluida), con tope.
    static func reachable(_ board: LightCyclesBoard, from start: LightCyclesCell, limit: Int) -> Int {
        guard board.isFree(start) else { return 0 }
        var seen = Set([start])
        var queue = [start]
        var k = 0
        while k < queue.count && seen.count < limit {
            let c = queue[k]; k += 1
            for d in LightCyclesDir.allCases {
                let n = c.moved(d)
                if board.isFree(n) && !seen.contains(n) {
                    seen.insert(n)
                    queue.append(n)
                }
            }
        }
        return seen.count
    }

    /// Celdas libres más cerca de `mine` que de `theirs` menos las más cerca del rival.
    static func voronoi(_ board: LightCyclesBoard, mine: LightCyclesCell, theirs: LightCyclesCell) -> Int {
        let a = distances(board, from: mine)
        let b = distances(board, from: theirs)
        var score = 0
        for (i, da) in a.enumerated() where da > 0 {
            let db = b[i]
            if db < 0 || da < db { score += 1 } else if db < da { score -= 1 }
        }
        return score
    }

    private static func distances(_ board: LightCyclesBoard, from start: LightCyclesCell) -> [Int] {
        var dist = [Int](repeating: -1, count: board.length * board.width)
        guard board.inBounds(start) else { return dist }
        dist[board.index(start)] = 0
        var queue = [start]
        var k = 0
        while k < queue.count {
            let c = queue[k]; k += 1
            let dc = dist[board.index(c)]
            for d in LightCyclesDir.allCases {
                let n = c.moved(d)
                if board.isFree(n) && dist[board.index(n)] < 0 {
                    dist[board.index(n)] = dc + 1
                    queue.append(n)
                }
            }
        }
        return dist
    }
}
