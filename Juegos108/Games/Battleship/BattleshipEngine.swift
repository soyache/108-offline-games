import Foundation

struct BattleshipShip: Equatable, Sendable {
    let length: Int
    let cells: [Int]
    var isHorizontal: Bool { cells.count < 2 || cells[1] - cells[0] == 1 }
}

enum BattleshipShot: Equatable, Sendable {
    case miss
    case hit
    case sunk(length: Int)
}

/// El mar de un jugador: sus barcos y los disparos que ha recibido. Casilla = fila * 10 + columna.
struct BattleshipGrid: Equatable, Sendable {
    static let size = 10
    static let fleet = [5, 4, 3, 3, 2]

    var ships: [BattleshipShip]
    var shots: Set<Int> = []

    init(ships: [BattleshipShip]) { self.ships = ships }

    /// Flota colocada al azar, sin barcos que se toquen (ni en diagonal).
    static func random<R: RandomNumberGenerator>(using rng: inout R) -> BattleshipGrid {
        var result: BattleshipGrid?
        while result == nil { result = attempt(using: &rng) }
        return result!
    }

    /// Un intento de colocar la flota; `nil` si un barco no cupo (casi nunca pasa).
    private static func attempt<R: RandomNumberGenerator>(using rng: inout R) -> BattleshipGrid? {
        var ships: [BattleshipShip] = []
        var blocked = Set<Int>()
        for length in fleet {
            var options: [[Int]] = []
            for horizontal in [true, false] {
                for start in 0..<(size * size) {
                    guard let cells = placement(start: start, length: length, horizontal: horizontal),
                          cells.allSatisfy({ !blocked.contains($0) }) else { continue }
                    options.append(cells)
                }
            }
            guard let cells = options.randomElement(using: &rng) else { return nil }
            ships.append(BattleshipShip(length: length, cells: cells))
            for c in cells { blocked.formUnion(neighborhood(of: c)) }
        }
        return BattleshipGrid(ships: ships)
    }

    /// Flota en formación, para que cada quien la acomode a su gusto.
    static func formation() -> BattleshipGrid {
        let starts = [12, 33, 51, 55, 74]
        return BattleshipGrid(ships: zip(fleet, starts).map { length, start in
            BattleshipShip(length: length, cells: (0..<length).map { start + $0 })
        })
    }

    // MARK: Acomodar la flota

    /// `true` si el barco `index` cabe en esas casillas sin tocar a otro (ni en diagonal).
    func fits(_ index: Int, at cells: [Int]) -> Bool {
        let others = Set(ships.indices.filter { $0 != index }.flatMap { ships[$0].cells })
        return cells.allSatisfy { Self.neighborhood(of: $0).allSatisfy { !others.contains($0) } }
    }

    /// Casillas del barco corrido `rows` y `columns`, sin salirse del mar.
    func shifted(_ index: Int, rows: Int, columns: Int) -> [Int] {
        let ship = ships[index], first = ship.cells[0]
        let maxRow = Self.size - (ship.isHorizontal ? 1 : ship.length)
        let maxColumn = Self.size - (ship.isHorizontal ? ship.length : 1)
        let r = min(max(first / Self.size + rows, 0), maxRow)
        let c = min(max(first % Self.size + columns, 0), maxColumn)
        return Self.placement(start: r * Self.size + c, length: ship.length, horizontal: ship.isHorizontal) ?? ship.cells
    }

    /// Casillas del barco girado sobre `pivot`, recorrido lo justo para no salirse del mar.
    func rotated(_ index: Int, around pivot: Int) -> [Int] {
        let ship = ships[index]
        let offset = ship.cells.firstIndex(of: pivot) ?? 0
        let pivot = ship.cells[offset]
        let horizontal = !ship.isHorizontal
        let limit = Self.size - ship.length
        let r = horizontal ? pivot / Self.size : min(max(pivot / Self.size - offset, 0), limit)
        let c = horizontal ? min(max(pivot % Self.size - offset, 0), limit) : pivot % Self.size
        return Self.placement(start: r * Self.size + c, length: ship.length, horizontal: horizontal) ?? ship.cells
    }

    /// Deja el barco en esas casillas, aunque toque a otro: se corrige antes de empezar.
    mutating func place(_ index: Int, at cells: [Int]) {
        ships[index] = BattleshipShip(length: ships[index].length, cells: cells)
    }

    /// Barcos que se tocan o se enciman. Con alguno no se puede empezar.
    var crowded: Set<Int> { Set(ships.indices.filter { !fits($0, at: ships[$0].cells) }) }

    static func random() -> BattleshipGrid {
        var rng = SystemRandomNumberGenerator()
        return random(using: &rng)
    }

    static func placement(start: Int, length: Int, horizontal: Bool) -> [Int]? {
        let r = start / size, c = start % size
        if horizontal {
            guard c + length <= size else { return nil }
            return (0..<length).map { start + $0 }
        } else {
            guard r + length <= size else { return nil }
            return (0..<length).map { start + $0 * size }
        }
    }

    /// La casilla y sus 8 vecinas (dentro del mar).
    static func neighborhood(of cell: Int) -> [Int] {
        let r = cell / size, c = cell % size
        var result: [Int] = []
        for dr in -1...1 {
            for dc in -1...1 {
                let nr = r + dr, nc = c + dc
                if nr >= 0, nr < size, nc >= 0, nc < size { result.append(nr * size + nc) }
            }
        }
        return result
    }

    /// Vecinas ortogonales.
    static func adjacent(to cell: Int) -> [Int] {
        let r = cell / size, c = cell % size
        return [(r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)]
            .filter { $0.0 >= 0 && $0.0 < size && $0.1 >= 0 && $0.1 < size }
            .map { $0.0 * size + $0.1 }
    }

    func shipIndex(at cell: Int) -> Int? { ships.firstIndex { $0.cells.contains(cell) } }

    func isSunk(_ index: Int) -> Bool { ships[index].cells.allSatisfy(shots.contains) }

    var allSunk: Bool { ships.indices.allSatisfy(isSunk) }

    var shipsAfloat: Int { ships.indices.filter { !isSunk($0) }.count }

    func isHit(_ cell: Int) -> Bool { shots.contains(cell) && shipIndex(at: cell) != nil }

    @discardableResult
    mutating func fire(at cell: Int) -> BattleshipShot? {
        guard !shots.contains(cell), (0..<(Self.size * Self.size)).contains(cell) else { return nil }
        shots.insert(cell)
        guard let index = shipIndex(at: cell) else { return .miss }
        return isSunk(index) ? .sunk(length: ships[index].length) : .hit
    }

    // MARK: Lo que sabe el rival (sin ver los barcos escondidos)

    /// Casillas tocadas de barcos que siguen a flote.
    var openHits: [Int] {
        shots.filter { cell in
            guard let i = shipIndex(at: cell) else { return false }
            return !isSunk(i)
        }.sorted()
    }

    /// Casillas que el rival sabe que son agua: fallos y alrededores de barcos hundidos.
    var knownWater: Set<Int> {
        var water = shots.filter { shipIndex(at: $0) == nil }
        for i in ships.indices where isSunk(i) {
            for c in ships[i].cells { water.formUnion(Self.neighborhood(of: c)) }
            water.subtract(ships[i].cells)
        }
        return water
    }

    /// `false` si ya se disparó ahí o si se sabe que es agua: junto a un barco destruido no puede haber otro.
    func isWorthFiring(at cell: Int) -> Bool { !shots.contains(cell) && !knownWater.contains(cell) }

    var sunkCells: Set<Int> {
        Set(ships.indices.filter(isSunk).flatMap { ships[$0].cells })
    }

    var remainingLengths: [Int] { ships.indices.filter { !isSunk($0) }.map { ships[$0].length } }
}

/// Computadora para Batalla naval. Solo usa lo que un jugador vería (agua, tocados, hundidos).
enum BattleshipAI {
    static func target<R: RandomNumberGenerator>(
        on grid: BattleshipGrid,
        difficulty: BotDifficulty,
        using rng: inout R
    ) -> Int? {
        let all = 0..<(BattleshipGrid.size * BattleshipGrid.size)
        let unknown = all.filter { !grid.shots.contains($0) }
        guard !unknown.isEmpty else { return nil }
        let hits = grid.openHits

        switch difficulty {
        case .easy:
            if !hits.isEmpty, Double.random(in: 0..<1, using: &rng) < 0.55 {
                let near = hits.flatMap { BattleshipGrid.adjacent(to: $0) }.filter { !grid.shots.contains($0) }
                if let pick = near.randomElement(using: &rng) { return pick }
            }
            return unknown.randomElement(using: &rng)

        case .medium:
            let water = grid.knownWater
            let candidates = unknown.filter { !water.contains($0) }
            if !hits.isEmpty {
                if let pick = alignedTargets(hits: hits, grid: grid, water: water).randomElement(using: &rng) { return pick }
                let near = hits.flatMap { BattleshipGrid.adjacent(to: $0) }.filter { !grid.shots.contains($0) && !water.contains($0) }
                if let pick = near.randomElement(using: &rng) { return pick }
            }
            // Patrón de tablero de ajedrez: ningún barco (mín. 2) se escapa.
            let parity = candidates.filter { ($0 / 10 + $0 % 10) % 2 == 0 }
            return (parity.isEmpty ? candidates : parity).randomElement(using: &rng) ?? unknown.randomElement(using: &rng)

        case .hard:
            let density = probability(grid)
            let best = density.values.max() ?? 0
            let top = density.filter { $0.value == best }.map(\.key)
            return top.randomElement(using: &rng) ?? unknown.randomElement(using: &rng)
        }
    }

    static func target(on grid: BattleshipGrid, difficulty: BotDifficulty) -> Int? {
        var rng = SystemRandomNumberGenerator()
        return target(on: grid, difficulty: difficulty, using: &rng)
    }

    /// Si hay dos o más tocados en línea, los extremos de esa línea.
    static func alignedTargets(hits: [Int], grid: BattleshipGrid, water: Set<Int>) -> [Int] {
        var result: [Int] = []
        let set = Set(hits)
        for h in hits {
            let r = h / 10, c = h % 10
            for (dr, dc) in [(0, 1), (1, 0)] {
                let nr = r + dr, nc = c + dc
                guard nr < 10, nc < 10, set.contains(nr * 10 + nc) else { continue }
                // Recorre la línea en ambos sentidos hasta encontrar una casilla sin disparar.
                for sign in [-1, 1] {
                    var rr = r, cc = c
                    while rr >= 0, rr < 10, cc >= 0, cc < 10, set.contains(rr * 10 + cc) {
                        rr += sign * dr; cc += sign * dc
                    }
                    if rr >= 0, rr < 10, cc >= 0, cc < 10 {
                        let cell = rr * 10 + cc
                        if !grid.shots.contains(cell), !water.contains(cell) { result.append(cell) }
                    }
                }
            }
        }
        return result
    }

    /// Mapa de probabilidad: cuántas posiciones posibles de los barcos restantes pasan por cada casilla.
    /// Las posiciones que explican tocados abiertos pesan mucho más.
    static func probability(_ grid: BattleshipGrid) -> [Int: Int] {
        let water = grid.knownWater
        let sunk = grid.sunkCells
        let hits = Set(grid.openHits)
        var density: [Int: Int] = [:]
        for length in grid.remainingLengths {
            for horizontal in [true, false] {
                for start in 0..<100 {
                    guard let cells = BattleshipGrid.placement(start: start, length: length, horizontal: horizontal),
                          cells.allSatisfy({ !water.contains($0) && !sunk.contains($0) }) else { continue }
                    let covered = cells.filter(hits.contains).count
                    // Las casillas disparadas que no son tocados abiertos ya están en `water` o `sunk`.
                    let weight = hits.isEmpty ? 1 : (covered == 0 ? 1 : 1 + covered * 40)
                    for c in cells where !grid.shots.contains(c) {
                        density[c, default: 0] += weight
                    }
                }
            }
        }
        return density
    }
}
