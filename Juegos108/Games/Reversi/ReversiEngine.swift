import Foundation

/// Tablero 8×8 de Reversi (Othello). Casilla = fila * 8 + columna.
struct ReversiBoard: Equatable, Sendable {
    var cells: [Int?] = Array(repeating: nil, count: 64)

    /// Posición inicial: `first` (quien empieza) tiene d5 y e4, como en Othello.
    init(first: Int) {
        let second = 1 - first
        cells[27] = second; cells[36] = second
        cells[28] = first; cells[35] = first
    }

    init(cells: [Int?]) { self.cells = cells }

    static let directions: [(Int, Int)] = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]

    func count(of player: Int) -> Int { cells.reduce(0) { $0 + ($1 == player ? 1 : 0) } }

    /// Fichas que se voltearían si `player` juega en `index`.
    func flips(_ player: Int, at index: Int) -> [Int] {
        guard cells[index] == nil else { return [] }
        let r0 = index / 8, c0 = index % 8
        var result: [Int] = []
        for (dr, dc) in Self.directions {
            var line: [Int] = []
            var r = r0 + dr, c = c0 + dc
            while r >= 0, r < 8, c >= 0, c < 8, let p = cells[r * 8 + c], p != player {
                line.append(r * 8 + c)
                r += dr; c += dc
            }
            if !line.isEmpty, r >= 0, r < 8, c >= 0, c < 8, cells[r * 8 + c] == player {
                result += line
            }
        }
        return result
    }

    func legalMoves(for player: Int) -> [Int] {
        (0..<64).filter { cells[$0] == nil && !flips(player, at: $0).isEmpty }
    }

    func hasMove(for player: Int) -> Bool {
        (0..<64).contains { cells[$0] == nil && !flips(player, at: $0).isEmpty }
    }

    /// Juega y devuelve las fichas volteadas.
    @discardableResult
    mutating func play(_ player: Int, at index: Int) -> [Int] {
        let flipped = flips(player, at: index)
        guard !flipped.isEmpty else { return [] }
        cells[index] = player
        for i in flipped { cells[i] = player }
        return flipped
    }

    func playing(_ player: Int, at index: Int) -> ReversiBoard {
        var copy = self
        copy.play(player, at: index)
        return copy
    }

    var isOver: Bool { !hasMove(for: 0) && !hasMove(for: 1) }
}

/// Computadora para Reversi.
enum ReversiAI {
    /// Valor posicional clásico de cada casilla.
    static let weights: [Int] = [
        120, -20, 20, 5, 5, 20, -20, 120,
        -20, -40, -5, -5, -5, -5, -40, -20,
        20, -5, 15, 3, 3, 15, -5, 20,
        5, -5, 3, 3, 3, 3, -5, 5,
        5, -5, 3, 3, 3, 3, -5, 5,
        20, -5, 15, 3, 3, 15, -5, 20,
        -20, -40, -5, -5, -5, -5, -40, -20,
        120, -20, 20, 5, 5, 20, -20, 120,
    ]

    static func move<R: RandomNumberGenerator>(
        on board: ReversiBoard,
        me: Int,
        difficulty: BotDifficulty,
        using rng: inout R
    ) -> Int? {
        let moves = board.legalMoves(for: me)
        guard !moves.isEmpty else { return nil }
        switch difficulty {
        case .easy:
            // Codicioso a medias: a veces la que más voltea, a veces cualquiera.
            if Double.random(in: 0..<1, using: &rng) < 0.5 { return moves.randomElement(using: &rng) }
            let best = moves.map { board.flips(me, at: $0).count }.max() ?? 0
            return moves.filter { board.flips(me, at: $0).count == best }.randomElement(using: &rng)
        case .medium:
            // Posicional a 1 jugada (toma esquinas, evita casillas X).
            if Double.random(in: 0..<1, using: &rng) < 0.1 { return moves.randomElement(using: &rng) }
            return best(board, me: me, depth: 2, moves: moves, using: &rng)
        case .hard:
            let empty = board.cells.filter { $0 == nil }.count
            return best(board, me: me, depth: empty <= 8 ? empty : 5, moves: moves, using: &rng)
        }
    }

    static func move(on board: ReversiBoard, me: Int, difficulty: BotDifficulty) -> Int? {
        var rng = SystemRandomNumberGenerator()
        return move(on: board, me: me, difficulty: difficulty, using: &rng)
    }

    private static func best<R: RandomNumberGenerator>(
        _ board: ReversiBoard, me: Int, depth: Int, moves: [Int], using rng: inout R
    ) -> Int? {
        var bestScore = Int.min
        var bestMoves: [Int] = []
        for move in moves {
            let score = -negamax(board.playing(me, at: move), player: 1 - me, depth: depth - 1,
                                 alpha: -10_000_000, beta: 10_000_000, passed: false)
            if score > bestScore {
                bestScore = score
                bestMoves = [move]
            } else if score == bestScore {
                bestMoves.append(move)
            }
        }
        return bestMoves.randomElement(using: &rng)
    }

    static func negamax(_ board: ReversiBoard, player: Int, depth: Int, alpha: Int, beta: Int, passed: Bool) -> Int {
        let moves = board.legalMoves(for: player)
        if moves.isEmpty {
            if passed {
                // Fin del juego: diferencia de fichas, muy pesada.
                let diff = board.count(of: player) - board.count(of: 1 - player)
                return diff * 100_000
            }
            return -negamax(board, player: 1 - player, depth: depth, alpha: -beta, beta: -alpha, passed: true)
        }
        if depth <= 0 { return evaluate(board, for: player) }
        var alpha = alpha
        var best = Int.min + 1
        // Esquinas primero para podar mejor.
        for move in moves.sorted(by: { weights[$0] > weights[$1] }) {
            let score = -negamax(board.playing(player, at: move), player: 1 - player, depth: depth - 1,
                                 alpha: -beta, beta: -alpha, passed: false)
            best = max(best, score)
            alpha = max(alpha, score)
            if alpha >= beta { break }
        }
        return best
    }

    /// Posición + movilidad.
    static func evaluate(_ board: ReversiBoard, for player: Int) -> Int {
        var score = 0
        for (i, cell) in board.cells.enumerated() {
            guard let p = cell else { continue }
            score += p == player ? weights[i] : -weights[i]
        }
        let mobility = board.legalMoves(for: player).count - board.legalMoves(for: 1 - player).count
        return score + mobility * 8
    }
}
