import Foundation

/// Tablero de Puntos y cajas de `n`×`n` cuadros ((n+1)×(n+1) puntos).
///
/// Líneas numeradas así:
/// - horizontales `h(r, c)` = `r * n + c`, con `r` en 0...n y `c` en 0..<n;
/// - verticales `v(r, c)` = `(n + 1) * n + r * (n + 1) + c`, con `r` en 0..<n y `c` en 0...n.
struct DotsAndBoxesBoard: Equatable, Sendable {
    let n: Int
    /// Dueño de cada línea trazada (para colorearla), o `nil`.
    var lines: [Int?]
    /// Dueño de cada cuadro cerrado, o `nil`.
    var boxes: [Int?]

    init(n: Int = 5) {
        self.n = n
        lines = Array(repeating: nil, count: 2 * n * (n + 1))
        boxes = Array(repeating: nil, count: n * n)
    }

    var horizontalCount: Int { (n + 1) * n }

    func h(_ r: Int, _ c: Int) -> Int { r * n + c }
    func v(_ r: Int, _ c: Int) -> Int { horizontalCount + r * (n + 1) + c }

    func isHorizontal(_ line: Int) -> Bool { line < horizontalCount }

    /// Puntos (fila, columna) en los extremos de la línea.
    func endpoints(_ line: Int) -> ((Int, Int), (Int, Int)) {
        if isHorizontal(line) {
            let r = line / n, c = line % n
            return ((r, c), (r, c + 1))
        }
        let k = line - horizontalCount
        let r = k / (n + 1), c = k % (n + 1)
        return ((r, c), (r + 1, c))
    }

    /// Las 4 líneas de un cuadro: arriba, abajo, izquierda, derecha.
    func sides(ofBox box: Int) -> [Int] {
        let r = box / n, c = box % n
        return [h(r, c), h(r + 1, c), v(r, c), v(r, c + 1)]
    }

    /// Cuadros (1 o 2) a los que pertenece una línea.
    func boxes(ofLine line: Int) -> [Int] {
        if isHorizontal(line) {
            let r = line / n, c = line % n
            return [r - 1, r].filter { $0 >= 0 && $0 < n }.map { $0 * n + c }
        }
        let k = line - horizontalCount
        let r = k / (n + 1), c = k % (n + 1)
        return [c - 1, c].filter { $0 >= 0 && $0 < n }.map { r * n + $0 }
    }

    func sidesDrawn(_ box: Int) -> Int { sides(ofBox: box).filter { lines[$0] != nil }.count }

    var freeLines: [Int] { lines.indices.filter { lines[$0] == nil } }
    var isOver: Bool { !lines.contains(where: { $0 == nil }) }

    func score(of player: Int) -> Int { boxes.reduce(0) { $0 + ($1 == player ? 1 : 0) } }

    /// Traza una línea. Devuelve los cuadros que cerró (si cerró alguno, el jugador repite).
    @discardableResult
    mutating func draw(_ line: Int, by player: Int) -> [Int] {
        guard lines.indices.contains(line), lines[line] == nil else { return [] }
        lines[line] = player
        var closed: [Int] = []
        for box in boxes(ofLine: line) where boxes[box] == nil && sidesDrawn(box) == 4 {
            boxes[box] = player
            closed.append(box)
        }
        return closed
    }

    /// Líneas que cierran un cuadro ya mismo.
    var closingLines: [Int] {
        freeLines.filter { line in boxes(ofLine: line).contains { sidesDrawn($0) == 3 } }
    }

    /// Líneas que no dejan ningún cuadro con 3 lados (no regalan nada).
    var safeLines: [Int] {
        freeLines.filter { line in boxes(ofLine: line).allSatisfy { sidesDrawn($0) < 2 } }
    }
}

/// Computadora para Puntos y cajas.
enum DotsAndBoxesAI {
    static func move<R: RandomNumberGenerator>(
        on board: DotsAndBoxesBoard,
        me: Int,
        difficulty: BotDifficulty,
        using rng: inout R
    ) -> Int? {
        let free = board.freeLines
        guard !free.isEmpty else { return nil }
        let closing = board.closingLines
        let safe = board.safeLines

        switch difficulty {
        case .easy:
            if !closing.isEmpty, Double.random(in: 0..<1, using: &rng) < 0.6 { return closing.randomElement(using: &rng) }
            if !safe.isEmpty, Double.random(in: 0..<1, using: &rng) < 0.5 { return safe.randomElement(using: &rng) }
            return free.randomElement(using: &rng)

        case .medium:
            if let take = closing.randomElement(using: &rng) { return take }
            if let quiet = safe.randomElement(using: &rng) { return quiet }
            return free.randomElement(using: &rng)

        case .hard:
            if !safe.isEmpty {
                if let take = closing.randomElement(using: &rng) { return take }
                return safe.randomElement(using: &rng)
            }
            // Fase final: todo regala algo.
            if !closing.isEmpty {
                return endgameCapture(board, closing: closing, using: &rng)
            }
            // Sacrificar la cadena más corta posible.
            var best: [Int] = []
            var bestGift = Int.max
            for line in free {
                var copy = board
                copy.draw(line, by: me)
                let gift = greedyCaptureCount(copy, player: 1 - me)
                if gift < bestGift {
                    bestGift = gift
                    best = [line]
                } else if gift == bestGift {
                    best.append(line)
                }
            }
            return best.randomElement(using: &rng)
        }
    }

    static func move(on board: DotsAndBoxesBoard, me: Int, difficulty: BotDifficulty) -> Int? {
        var rng = SystemRandomNumberGenerator()
        return move(on: board, me: me, difficulty: difficulty, using: &rng)
    }

    /// En la fase final, tomar cuadros, pero con "doble trato": si al tomar todo la cadena
    /// tendría que abrir otra más larga al rival, deja los dos últimos cuadros sin cerrar.
    private static func endgameCapture<R: RandomNumberGenerator>(
        _ board: DotsAndBoxesBoard, closing: [Int], using rng: inout R
    ) -> Int? {
        // Cuántos cuadros puede tomar de corrido desde aquí.
        let available = greedyCaptureCount(board, player: 0)
        let remainingAfter = board.boxes.filter { $0 == nil }.count - available
        // Si es la última cadena, o la cadena es larga y queda poco, tomarla toda.
        if remainingAfter < 3 || available != 2 {
            return closing.randomElement(using: &rng)
        }
        // Exactamente dos cuadros por tomar y queda más tablero: doble trato
        // (trazar la línea del fondo de la cadena para regalar 2 y conservar el control).
        let free = board.freeLines
        for line in free where !closing.contains(line) {
            var copy = board
            let closed = copy.draw(line, by: 0)
            guard closed.isEmpty else { continue }
            // La línea no debe abrir cuadros nuevos: solo afectar cuadros que ya tenían 2+ lados
            // y que el rival tomará de todos modos.
            let touchesOnlyChain = board.boxes(ofLine: line).allSatisfy { board.sidesDrawn($0) >= 2 }
            if touchesOnlyChain, greedyCaptureCount(copy, player: 1) == 2 {
                let futureGift = closing.allSatisfy { copy.lines[$0] == nil }
                if futureGift { return line }
            }
        }
        return closing.randomElement(using: &rng)
    }

    /// Cuántos cuadros toma `player` si cierra todo lo que pueda de corrido.
    static func greedyCaptureCount(_ board: DotsAndBoxesBoard, player: Int) -> Int {
        var copy = board
        var total = 0
        while let line = copy.closingLines.first {
            total += copy.draw(line, by: player).count
        }
        return total
    }
}
