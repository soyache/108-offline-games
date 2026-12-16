import Foundation

/// Generador y solucionador de Sudoku (9×9). Las casillas son 0…80; 0 = vacía.
enum SudokuEngine {
    static func row(_ i: Int) -> Int { i / 9 }
    static func col(_ i: Int) -> Int { i % 9 }
    static func box(_ i: Int) -> Int { (i / 27) * 3 + (i % 9) / 3 }

    /// Casillas que "ven" a `i` (misma fila, columna o caja).
    static let peers: [[Int]] = (0..<81).map { i in
        (0..<81).filter { j in
            j != i && (SudokuEngine.row(j) == SudokuEngine.row(i)
                || SudokuEngine.col(j) == SudokuEngine.col(i)
                || SudokuEngine.box(j) == SudokuEngine.box(i))
        }
    }

    /// ¿Se puede poner `value` en `i` sin repetir?
    static func canPlace(_ value: Int, at i: Int, in grid: [Int]) -> Bool {
        !peers[i].contains { grid[$0] == value }
    }

    /// Cuenta soluciones hasta `limit` (2 basta para saber si es única).
    static func countSolutions(_ grid: [Int], limit: Int = 2) -> Int {
        var g = grid
        var rows = [Int](repeating: 0, count: 9)
        var cols = [Int](repeating: 0, count: 9)
        var boxes = [Int](repeating: 0, count: 9)
        for i in 0..<81 where g[i] != 0 {
            let bit = 1 << g[i]
            if rows[row(i)] & bit != 0 || cols[col(i)] & bit != 0 || boxes[box(i)] & bit != 0 { return 0 }
            rows[row(i)] |= bit; cols[col(i)] |= bit; boxes[box(i)] |= bit
        }
        var count = 0
        func search() {
            if count >= limit { return }
            // Casilla vacía con menos opciones.
            var best = -1
            var bestMask = 0
            var bestCount = 10
            for i in 0..<81 where g[i] == 0 {
                let used = rows[row(i)] | cols[col(i)] | boxes[box(i)]
                let mask = ~used & 0x3FE
                let n = mask.nonzeroBitCount
                if n < bestCount {
                    best = i; bestMask = mask; bestCount = n
                    if n <= 1 { break }
                }
            }
            if best == -1 { count += 1; return }
            if bestCount == 0 { return }
            for v in 1...9 where bestMask & (1 << v) != 0 {
                let bit = 1 << v
                g[best] = v
                rows[row(best)] |= bit; cols[col(best)] |= bit; boxes[box(best)] |= bit
                search()
                rows[row(best)] &= ~bit; cols[col(best)] &= ~bit; boxes[box(best)] &= ~bit
                g[best] = 0
                if count >= limit { return }
            }
        }
        search()
        return count
    }

    /// Resuelve (o `nil` si no tiene solución).
    static func solve(_ grid: [Int]) -> [Int]? {
        var g = grid
        func search() -> Bool {
            guard let i = g.firstIndex(of: 0) else { return true }
            for v in 1...9 where canPlace(v, at: i, in: g) {
                g[i] = v
                if search() { return true }
            }
            g[i] = 0
            return false
        }
        return search() ? g : nil
    }

    /// Un tablero lleno y válido al azar.
    static func randomSolution<G: RandomNumberGenerator>(using rng: inout G) -> [Int] {
        var g = [Int](repeating: 0, count: 81)
        let order: [[Int]] = (0..<81).map { _ in Array(1...9).shuffled(using: &rng) }
        func fill(_ i: Int) -> Bool {
            if i == 81 { return true }
            for v in order[i] where canPlace(v, at: i, in: g) {
                g[i] = v
                if fill(i + 1) { return true }
            }
            g[i] = 0
            return false
        }
        _ = fill(0)
        return g
    }

    /// Crea un puzzle con solución única y aproximadamente `givens` pistas.
    static func makePuzzle<G: RandomNumberGenerator>(givens: Int, using rng: inout G) -> (puzzle: [Int], solution: [Int]) {
        let solution = randomSolution(using: &rng)
        var puzzle = solution
        var filled = 81
        for i in Array(0..<81).shuffled(using: &rng) where filled > givens {
            let saved = puzzle[i]
            puzzle[i] = 0
            if countSolutions(puzzle, limit: 2) == 1 {
                filled -= 1
            } else {
                puzzle[i] = saved
            }
        }
        return (puzzle, solution)
    }

    static func makePuzzle(givens: Int) -> (puzzle: [Int], solution: [Int]) {
        var rng = SystemRandomNumberGenerator()
        return makePuzzle(givens: givens, using: &rng)
    }
}
