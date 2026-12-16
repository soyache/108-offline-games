import Foundation

/// Tablero 3×3. Cada casilla guarda el índice del jugador (0 o 1) o `nil`.
struct TicTacToeBoard: Equatable {
    var cells: [Int?] = Array(repeating: nil, count: 9)

    static let lines: [[Int]] = [
        [0, 1, 2], [3, 4, 5], [6, 7, 8],
        [0, 3, 6], [1, 4, 7], [2, 5, 8],
        [0, 4, 8], [2, 4, 6],
    ]

    var emptyCells: [Int] { cells.indices.filter { cells[$0] == nil } }
    var isFull: Bool { !cells.contains(where: { $0 == nil }) }

    func winner() -> (player: Int, line: [Int])? {
        for line in Self.lines {
            if let p = cells[line[0]], cells[line[1]] == p, cells[line[2]] == p {
                return (p, line)
            }
        }
        return nil
    }

    func placing(_ player: Int, at index: Int) -> TicTacToeBoard {
        var copy = self
        copy.cells[index] = player
        return copy
    }
}

/// Computadora para el Gato.
enum TicTacToeAI {
    static func move<R: RandomNumberGenerator>(
        on board: TicTacToeBoard,
        me: Int,
        difficulty: BotDifficulty,
        using rng: inout R
    ) -> Int? {
        let empty = board.emptyCells
        guard !empty.isEmpty else { return nil }
        let opponent = 1 - me

        switch difficulty {
        case .easy:
            // A veces ve la jugada ganadora, casi nunca bloquea.
            if Double.random(in: 0..<1, using: &rng) < 0.4, let win = winningMove(board, for: me) { return win }
            if Double.random(in: 0..<1, using: &rng) < 0.15, let block = winningMove(board, for: opponent) { return block }
            return empty.randomElement(using: &rng)

        case .medium:
            if let win = winningMove(board, for: me) { return win }
            if Double.random(in: 0..<1, using: &rng) < 0.85, let block = winningMove(board, for: opponent) { return block }
            if Double.random(in: 0..<1, using: &rng) < 0.3 { return empty.randomElement(using: &rng) }
            if board.cells[4] == nil { return 4 }
            let corners = [0, 2, 6, 8].filter { board.cells[$0] == nil }
            return corners.randomElement(using: &rng) ?? empty.randomElement(using: &rng)

        case .hard:
            // Minimax perfecto; entre jugadas igual de buenas elige al azar para variar.
            var bestScore = Int.min
            var best: [Int] = []
            for index in empty {
                let score = minimax(board.placing(me, at: index), me: me, turn: opponent, depth: 1)
                if score > bestScore {
                    bestScore = score
                    best = [index]
                } else if score == bestScore {
                    best.append(index)
                }
            }
            return best.randomElement(using: &rng)
        }
    }

    static func move(on board: TicTacToeBoard, me: Int, difficulty: BotDifficulty) -> Int? {
        var rng = SystemRandomNumberGenerator()
        return move(on: board, me: me, difficulty: difficulty, using: &rng)
    }

    /// Casilla que completa una línea para `player`, si existe.
    static func winningMove(_ board: TicTacToeBoard, for player: Int) -> Int? {
        board.emptyCells.first { board.placing(player, at: $0).winner()?.player == player }
    }

    /// +10 si gana `me`, −10 si pierde (ajustado por profundidad para preferir ganar rápido).
    static func minimax(_ board: TicTacToeBoard, me: Int, turn: Int, depth: Int) -> Int {
        if let w = board.winner() {
            return w.player == me ? 10 - depth : depth - 10
        }
        if board.isFull { return 0 }
        let scores = board.emptyCells.map {
            minimax(board.placing(turn, at: $0), me: me, turn: 1 - turn, depth: depth + 1)
        }
        return turn == me ? scores.max()! : scores.min()!
    }
}
