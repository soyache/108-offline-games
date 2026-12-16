import Foundation

/// Una ficha de Damas.
struct CheckersPiece: Equatable, Hashable, Sendable {
    let owner: Int
    var isKing = false
    /// Identidad estable (casilla inicial) para animar el deslizamiento en la vista.
    var id = 0
}

/// Ficha y la casilla donde está.
struct CheckersPlacedPiece: Identifiable {
    let square: Int
    let piece: CheckersPiece
    var id: Int { piece.id }
}

/// Una jugada completa: recorrido de casillas (incluye la de salida) y fichas capturadas.
struct CheckersMove: Equatable, Hashable, Sendable {
    var path: [Int]
    var captured: [Int] = []

    var from: Int { path[0] }
    var to: Int { path[path.count - 1] }
    var isCapture: Bool { !captured.isEmpty }
}

/// Tablero 8×8 de Damas (reglas americanas/inglesas). Casilla = fila * 8 + columna, fila 0 arriba.
/// El jugador `bottom` empieza abajo y avanza hacia la fila 0.
struct CheckersBoard: Equatable, Sendable {
    static let size = 8
    /// Jugadas seguidas sin captura ni avance de peón que declaran empate.
    static let drawLimit = 40

    var squares: [CheckersPiece?] = Array(repeating: nil, count: 64)
    let bottom: Int
    var quietMoves = 0

    init(bottom: Int) {
        self.bottom = bottom
        for row in 0..<Self.size {
            for col in 0..<Self.size where Self.isDark(row: row, col: col) {
                let index = row * 8 + col
                if row < 3 { squares[index] = CheckersPiece(owner: 1 - bottom, id: index) }
                if row > 4 { squares[index] = CheckersPiece(owner: bottom, id: index) }
            }
        }
    }

    static func isDark(row: Int, col: Int) -> Bool { (row + col) % 2 == 1 }

    /// Dirección de avance de los peones de `player` (−1 = hacia arriba).
    func forward(for player: Int) -> Int { player == bottom ? -1 : 1 }

    /// Fila donde se corona un peón de `player`.
    func promotionRow(for player: Int) -> Int { player == bottom ? 0 : Self.size - 1 }

    func pieces(of player: Int) -> [Int] { squares.indices.filter { squares[$0]?.owner == player } }

    var placedPieces: [CheckersPlacedPiece] {
        squares.indices.compactMap { i in squares[i].map { CheckersPlacedPiece(square: i, piece: $0) } }
    }

    func count(of player: Int) -> Int { squares.reduce(0) { $0 + ($1?.owner == player ? 1 : 0) } }

    private func directions(for piece: CheckersPiece) -> [(Int, Int)] {
        let f = forward(for: piece.owner)
        return piece.isKing ? [(-1, -1), (-1, 1), (1, -1), (1, 1)] : [(f, -1), (f, 1)]
    }

    private static func valid(_ r: Int, _ c: Int) -> Bool { r >= 0 && r < size && c >= 0 && c < size }

    /// Todas las jugadas legales de `player`. Si hay capturas, solo capturas (obligatorias).
    func legalMoves(for player: Int) -> [CheckersMove] {
        var captures: [CheckersMove] = []
        var simple: [CheckersMove] = []
        for index in pieces(of: player) {
            let jumps = captureMoves(from: index)
            if !jumps.isEmpty {
                captures += jumps
            } else if captures.isEmpty, let piece = squares[index] {
                let r = index / 8, c = index % 8
                for (dr, dc) in directions(for: piece) {
                    let nr = r + dr, nc = c + dc
                    if Self.valid(nr, nc), squares[nr * 8 + nc] == nil {
                        simple.append(CheckersMove(path: [index, nr * 8 + nc]))
                    }
                }
            }
        }
        return captures.isEmpty ? simple : captures
    }

    /// Secuencias de captura máximas desde `index` (se encadenan saltos; coronar termina el turno).
    func captureMoves(from index: Int) -> [CheckersMove] {
        guard let piece = squares[index] else { return [] }
        var result: [CheckersMove] = []
        var work = self
        work.squares[index] = nil  // la ficha que salta deja su casilla libre
        work.extendJumps(piece: piece, at: index, move: CheckersMove(path: [index]), into: &result)
        return result
    }

    private func extendJumps(piece: CheckersPiece, at index: Int, move: CheckersMove, into result: inout [CheckersMove]) {
        let r = index / 8, c = index % 8
        var extended = false
        for (dr, dc) in directions(for: piece) {
            let mr = r + dr, mc = c + dc, lr = r + 2 * dr, lc = c + 2 * dc
            guard Self.valid(lr, lc) else { continue }
            let mid = mr * 8 + mc, land = lr * 8 + lc
            guard let victim = squares[mid], victim.owner != piece.owner,
                  !move.captured.contains(mid), squares[land] == nil else { continue }
            extended = true
            var next = move
            next.path.append(land)
            next.captured.append(mid)
            let promotes = !piece.isKing && (lr == 0 || lr == Self.size - 1)
            if promotes {
                result.append(next)
            } else {
                extendJumps(piece: piece, at: land, move: next, into: &result)
            }
        }
        if !extended, move.path.count > 1 { result.append(move) }
    }

    /// Aplica una jugada (se asume legal).
    mutating func apply(_ move: CheckersMove) {
        guard var piece = squares[move.from] else { return }
        squares[move.from] = nil
        for cap in move.captured { squares[cap] = nil }
        let row = move.to / 8
        let wasKing = piece.isKing
        if !piece.isKing, row == promotionRow(for: piece.owner) {
            piece.isKing = true
        }
        squares[move.to] = piece
        if move.isCapture || !wasKing { quietMoves = 0 } else { quietMoves += 1 }
    }

    func applying(_ move: CheckersMove) -> CheckersBoard {
        var copy = self
        copy.apply(move)
        return copy
    }

    var isDrawByQuietMoves: Bool { quietMoves >= Self.drawLimit }
}

/// Computadora para Damas.
enum CheckersAI {
    static func move<R: RandomNumberGenerator>(
        on board: CheckersBoard,
        me: Int,
        difficulty: BotDifficulty,
        using rng: inout R
    ) -> CheckersMove? {
        let moves = board.legalMoves(for: me)
        guard !moves.isEmpty else { return nil }
        switch difficulty {
        case .easy:
            // Captura cuando es obligatorio (ya viene filtrado), si no, al azar con algo de sentido.
            if Double.random(in: 0..<1, using: &rng) < 0.5 { return moves.randomElement(using: &rng) }
            return best(board, me: me, depth: 1, moves: moves, using: &rng)
        case .medium:
            if Double.random(in: 0..<1, using: &rng) < 0.15 { return moves.randomElement(using: &rng) }
            return best(board, me: me, depth: 3, moves: moves, using: &rng)
        case .hard:
            return best(board, me: me, depth: 6, moves: moves, using: &rng)
        }
    }

    static func move(on board: CheckersBoard, me: Int, difficulty: BotDifficulty) -> CheckersMove? {
        var rng = SystemRandomNumberGenerator()
        return move(on: board, me: me, difficulty: difficulty, using: &rng)
    }

    private static func best<R: RandomNumberGenerator>(
        _ board: CheckersBoard, me: Int, depth: Int, moves: [CheckersMove], using rng: inout R
    ) -> CheckersMove? {
        var bestScore = Int.min
        var bestMoves: [CheckersMove] = []
        for move in moves {
            let score = -negamax(board.applying(move), player: 1 - me, depth: depth - 1,
                                 alpha: -1_000_000, beta: 1_000_000)
            if score > bestScore {
                bestScore = score
                bestMoves = [move]
            } else if score == bestScore {
                bestMoves.append(move)
            }
        }
        return bestMoves.randomElement(using: &rng)
    }

    static func negamax(_ board: CheckersBoard, player: Int, depth: Int, alpha: Int, beta: Int) -> Int {
        let moves = board.legalMoves(for: player)
        if moves.isEmpty { return -100_000 - depth }
        if board.isDrawByQuietMoves { return 0 }
        // Si hay capturas pendientes, seguimos un poco más para no cortar a media pelea.
        if depth <= 0, !(moves.first?.isCapture ?? false) || depth < -4 {
            return evaluate(board, for: player)
        }
        var alpha = alpha
        var best = Int.min + 1
        for move in moves.sorted(by: { $0.captured.count > $1.captured.count }) {
            let score = -negamax(board.applying(move), player: 1 - player, depth: depth - 1, alpha: -beta, beta: -alpha)
            best = max(best, score)
            alpha = max(alpha, score)
            if alpha >= beta { break }
        }
        return best
    }

    /// Material (peón 100, dama 170) + avance + control del centro + fila de atrás protegida.
    static func evaluate(_ board: CheckersBoard, for player: Int) -> Int {
        var score = 0
        for (index, square) in board.squares.enumerated() {
            guard let piece = square else { continue }
            let row = index / 8, col = index % 8
            var value = piece.isKing ? 170 : 100
            if !piece.isKing {
                let advance = piece.owner == board.bottom ? (7 - row) : row
                value += advance * 4
                let homeRow = piece.owner == board.bottom ? 7 : 0
                if row == homeRow { value += 6 }
            }
            if (2...5).contains(col), (2...5).contains(row) { value += 5 }
            score += piece.owner == player ? value : -value
        }
        return score
    }
}
