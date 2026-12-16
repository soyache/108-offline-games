import Foundation

struct MinesweeperCell: Hashable {
    var isMine = false
    var isRevealed = false
    var isFlagged = false
    /// Minas vecinas.
    var count = 0
}

/// Reglas de Buscaminas. Las minas se colocan en el primer toque (que nunca es mina).
struct MinesweeperBoard {
    let rows: Int
    let cols: Int
    let mineCount: Int
    private(set) var cells: [MinesweeperCell]
    private(set) var minesPlaced = false
    private(set) var exploded: Int?

    init(rows: Int, cols: Int, mines: Int) {
        self.rows = rows
        self.cols = cols
        self.mineCount = max(0, min(mines, rows * cols - 9))
        self.cells = Array(repeating: MinesweeperCell(), count: rows * cols)
    }

    /// Tablero con minas fijas (pruebas).
    init(rows: Int, cols: Int, mineIndices: Set<Int>) {
        self.rows = rows
        self.cols = cols
        self.mineCount = mineIndices.count
        self.cells = Array(repeating: MinesweeperCell(), count: rows * cols)
        placeMines(mineIndices)
    }

    func index(_ r: Int, _ c: Int) -> Int { r * cols + c }

    func neighbors(of i: Int) -> [Int] {
        let r = i / cols, c = i % cols
        var out: [Int] = []
        for dr in -1...1 {
            for dc in -1...1 where !(dr == 0 && dc == 0) {
                let nr = r + dr, nc = c + dc
                if nr >= 0, nr < rows, nc >= 0, nc < cols { out.append(index(nr, nc)) }
            }
        }
        return out
    }

    private mutating func placeMines(_ mines: Set<Int>) {
        for i in mines { cells[i].isMine = true }
        for i in cells.indices {
            cells[i].count = neighbors(of: i).filter { cells[$0].isMine }.count
        }
        minesPlaced = true
    }

    private mutating func placeMines(avoiding safe: Int) {
        let forbidden = Set(neighbors(of: safe) + [safe])
        let candidates = cells.indices.filter { !forbidden.contains($0) }.shuffled()
        placeMines(Set(candidates.prefix(mineCount)))
    }

    var flagsPlaced: Int { cells.filter(\.isFlagged).count }
    var revealedCount: Int { cells.filter(\.isRevealed).count }
    var isWon: Bool { minesPlaced && exploded == nil && revealedCount == cells.count - mineCount }
    var isLost: Bool { exploded != nil }

    /// Destapa una casilla. Si es un número ya destapado con sus banderas completas, destapa alrededor ("chord").
    mutating func reveal(_ i: Int) {
        guard exploded == nil, cells.indices.contains(i), !cells[i].isFlagged else { return }
        if !minesPlaced { placeMines(avoiding: i) }
        if cells[i].isRevealed {
            chord(i)
            return
        }
        open(i)
    }

    private mutating func open(_ start: Int) {
        if cells[start].isMine {
            cells[start].isRevealed = true
            exploded = start
            return
        }
        var stack = [start]
        while let i = stack.popLast() {
            guard !cells[i].isRevealed, !cells[i].isFlagged else { continue }
            cells[i].isRevealed = true
            if cells[i].count == 0 {
                stack.append(contentsOf: neighbors(of: i).filter { !cells[$0].isRevealed })
            }
        }
    }

    private mutating func chord(_ i: Int) {
        let around = neighbors(of: i)
        let flags = around.filter { cells[$0].isFlagged }.count
        guard cells[i].count > 0, flags == cells[i].count else { return }
        for n in around where !cells[n].isRevealed && !cells[n].isFlagged {
            open(n)
            if exploded != nil { return }
        }
    }

    mutating func toggleFlag(_ i: Int) {
        guard exploded == nil, cells.indices.contains(i), !cells[i].isRevealed else { return }
        cells[i].isFlagged.toggle()
    }

    /// Al perder: muestra todas las minas.
    mutating func revealAllMines() {
        for i in cells.indices where cells[i].isMine { cells[i].isRevealed = true }
    }

    /// Al ganar: pone banderas en todas las minas.
    mutating func flagAllMines() {
        for i in cells.indices where cells[i].isMine { cells[i].isFlagged = true }
    }
}
