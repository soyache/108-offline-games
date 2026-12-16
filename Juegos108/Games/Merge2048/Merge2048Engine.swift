import Foundation

/// Dirección de un deslizamiento.
enum Merge2048Direction: CaseIterable {
    case up, down, left, right
}

/// Una ficha con identidad (para animar su movimiento).
struct Merge2048Tile: Identifiable, Hashable {
    let id: Int
    var value: Int
    var row: Int
    var col: Int
    /// `true` en el movimiento en que nació de una fusión (para el "pop").
    var merged = false
    /// `true` si acaba de aparecer.
    var isNew = false
}

/// Reglas de 2048: tablero 4×4, deslizar junta fichas iguales y suma puntos.
struct Merge2048Board {
    static let size = 4
    private(set) var tiles: [Merge2048Tile] = []
    private(set) var score = 0
    private var nextID = 0

    init() {}

    /// Tablero a partir de valores (0 = vacío). Útil para pruebas.
    init(values: [[Int]]) {
        for (r, row) in values.enumerated() {
            for (c, v) in row.enumerated() where v != 0 {
                tiles.append(Merge2048Tile(id: nextID, value: v, row: r, col: c))
                nextID += 1
            }
        }
    }

    var grid: [[Int]] {
        var g = Array(repeating: Array(repeating: 0, count: Self.size), count: Self.size)
        for t in tiles { g[t.row][t.col] = t.value }
        return g
    }

    var maxTile: Int { tiles.map(\.value).max() ?? 0 }

    var emptyCells: [(Int, Int)] {
        let g = grid
        var out: [(Int, Int)] = []
        for r in 0..<Self.size { for c in 0..<Self.size where g[r][c] == 0 { out.append((r, c)) } }
        return out
    }

    /// Agrega una ficha (90 % un 2, 10 % un 4) en una casilla vacía al azar.
    mutating func spawn<G: RandomNumberGenerator>(using rng: inout G) {
        guard let (r, c) = emptyCells.randomElement(using: &rng) else { return }
        let value = Double.random(in: 0..<1, using: &rng) < 0.9 ? 2 : 4
        tiles.append(Merge2048Tile(id: nextID, value: value, row: r, col: c, isNew: true))
        nextID += 1
    }

    mutating func spawn() {
        var rng = SystemRandomNumberGenerator()
        spawn(using: &rng)
    }

    /// Desliza. Devuelve `false` si nada se movió.
    @discardableResult
    mutating func slide(_ direction: Merge2048Direction) -> Bool {
        // Limpia marcas del turno anterior.
        for i in tiles.indices {
            tiles[i].merged = false
            tiles[i].isNew = false
        }
        var moved = false
        var result: [Merge2048Tile] = []
        for line in 0..<Self.size {
            // Fichas de esta línea, en orden desde el borde hacia el que se desliza.
            let lineTiles = tiles
                .filter { direction.isHorizontal ? $0.row == line : $0.col == line }
                .sorted { a, b in
                    let pa = direction.isHorizontal ? a.col : a.row
                    let pb = direction.isHorizontal ? b.col : b.row
                    return direction.towardsStart ? pa < pb : pa > pb
                }
            var slot = 0
            var i = 0
            while i < lineTiles.count {
                var tile = lineTiles[i]
                let oldPos = (tile.row, tile.col)
                if i + 1 < lineTiles.count, lineTiles[i + 1].value == tile.value {
                    tile.value *= 2
                    tile.merged = true
                    score += tile.value
                    i += 2
                    moved = true
                } else {
                    i += 1
                }
                let pos = direction.towardsStart ? slot : Self.size - 1 - slot
                if direction.isHorizontal { tile.col = pos } else { tile.row = pos }
                if oldPos != (tile.row, tile.col) { moved = true }
                result.append(tile)
                slot += 1
            }
        }
        if moved { tiles = result }
        return moved
    }

    var canMove: Bool {
        if !emptyCells.isEmpty { return true }
        let g = grid
        for r in 0..<Self.size {
            for c in 0..<Self.size {
                if c + 1 < Self.size, g[r][c] == g[r][c + 1] { return true }
                if r + 1 < Self.size, g[r][c] == g[r + 1][c] { return true }
            }
        }
        return false
    }
}

extension Merge2048Direction {
    var isHorizontal: Bool { self == .left || self == .right }
    /// Hacia la fila/columna 0.
    var towardsStart: Bool { self == .left || self == .up }
}
