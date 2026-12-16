import Foundation

/// Tablero de Conecta 4: 7 columnas × 6 filas. La fila 0 es la de arriba.
/// Cada casilla guarda el índice del jugador (0 o 1) o `nil`.
struct ConnectFourBoard: Equatable, Sendable {
    static let columns = 7
    static let rows = 6

    var cells: [Int?] = Array(repeating: nil, count: columns * rows)

    static func index(row: Int, col: Int) -> Int { row * columns + col }

    subscript(row: Int, col: Int) -> Int? {
        get { cells[Self.index(row: row, col: col)] }
        set { cells[Self.index(row: row, col: col)] = newValue }
    }

    var isFull: Bool { (0..<Self.columns).allSatisfy { self[0, $0] != nil } }

    func canDrop(in col: Int) -> Bool { (0..<Self.columns).contains(col) && self[0, col] == nil }

    var legalColumns: [Int] { (0..<Self.columns).filter(canDrop) }

    /// Fila donde caería una ficha en `col`, o `nil` si la columna está llena.
    func landingRow(in col: Int) -> Int? {
        guard canDrop(in: col) else { return nil }
        for row in stride(from: Self.rows - 1, through: 0, by: -1) where self[row, col] == nil {
            return row
        }
        return nil
    }

    /// Deja caer una ficha. Devuelve la fila donde quedó.
    @discardableResult
    mutating func drop(_ player: Int, in col: Int) -> Int? {
        guard let row = landingRow(in: col) else { return nil }
        self[row, col] = player
        return row
    }

    func dropping(_ player: Int, in col: Int) -> ConnectFourBoard {
        var copy = self
        copy.drop(player, in: col)
        return copy
    }

    /// Las cuatro direcciones en que se puede alinear: →, ↓, ↘, ↗.
    static let directions: [(Int, Int)] = [(0, 1), (1, 0), (1, 1), (-1, 1)]

    /// Ganador y las casillas (índices) de la línea ganadora.
    func winner() -> (player: Int, line: [Int])? {
        for row in 0..<Self.rows {
            for col in 0..<Self.columns {
                guard let p = self[row, col] else { continue }
                for (dr, dc) in Self.directions {
                    var line = [Self.index(row: row, col: col)]
                    var r = row + dr, c = col + dc
                    while r >= 0, r < Self.rows, c >= 0, c < Self.columns, self[r, c] == p {
                        line.append(Self.index(row: r, col: c))
                        r += dr; c += dc
                    }
                    if line.count >= 4 { return (p, line) }
                }
            }
        }
        return nil
    }
}

/// Computadora para Conecta 4.
enum ConnectFourAI {
    static func move<R: RandomNumberGenerator>(
        on board: ConnectFourBoard,
        me: Int,
        difficulty: BotDifficulty,
        using rng: inout R
    ) -> Int? {
        let legal = board.legalColumns
        guard !legal.isEmpty else { return nil }
        let opponent = 1 - me

        switch difficulty {
        case .easy:
            if Double.random(in: 0..<1, using: &rng) < 0.5, let win = winningColumn(board, for: me) { return win }
            if Double.random(in: 0..<1, using: &rng) < 0.3, let block = winningColumn(board, for: opponent) { return block }
            // Prefiere un poco el centro, como haría alguien que empieza.
            let weighted = legal.flatMap { col in Array(repeating: col, count: 4 - abs(col - 3)) }
            return weighted.randomElement(using: &rng)

        case .medium:
            if let win = winningColumn(board, for: me) { return win }
            if let block = winningColumn(board, for: opponent) { return block }
            if Double.random(in: 0..<1, using: &rng) < 0.2 { return safeColumns(board, me: me).randomElement(using: &rng) ?? legal.randomElement(using: &rng) }
            return best(board, me: me, depth: 3, using: &rng)

        case .hard:
            if let win = winningColumn(board, for: me) { return win }
            if let block = winningColumn(board, for: opponent) { return block }
            return best(board, me: me, depth: 6, using: &rng)
        }
    }

    static func move(on board: ConnectFourBoard, me: Int, difficulty: BotDifficulty) -> Int? {
        var rng = SystemRandomNumberGenerator()
        return move(on: board, me: me, difficulty: difficulty, using: &rng)
    }

    static func winningColumn(_ board: ConnectFourBoard, for player: Int) -> Int? {
        board.legalColumns.first { board.dropping(player, in: $0).winner()?.player == player }
    }

    /// Columnas que no le regalan al rival una victoria inmediata encima.
    static func safeColumns(_ board: ConnectFourBoard, me: Int) -> [Int] {
        board.legalColumns.filter { winningColumn(board.dropping(me, in: $0), for: 1 - me) == nil }
    }

    /// Orden de búsqueda: centro primero (poda mucho mejor).
    static let order = [3, 2, 4, 1, 5, 0, 6]

    private static func best<R: RandomNumberGenerator>(_ board: ConnectFourBoard, me: Int, depth: Int, using rng: inout R) -> Int? {
        var bestScore = Int.min
        var bestCols: [Int] = []
        for col in order where board.canDrop(in: col) {
            let score = -negamax(board.dropping(me, in: col), player: 1 - me, depth: depth - 1,
                                 alpha: -1_000_000, beta: 1_000_000)
            if score > bestScore {
                bestScore = score
                bestCols = [col]
            } else if score == bestScore {
                bestCols.append(col)
            }
        }
        return bestCols.randomElement(using: &rng)
    }

    /// Puntaje desde el punto de vista de `player` (a quien le toca).
    static func negamax(_ board: ConnectFourBoard, player: Int, depth: Int, alpha: Int, beta: Int) -> Int {
        if let w = board.winner() {
            // Gana el que acaba de jugar (el rival de `player`). Preferir victorias rápidas.
            return w.player == player ? 100_000 + depth : -100_000 - depth
        }
        if board.isFull { return 0 }
        if depth == 0 { return evaluate(board, for: player) }
        var alpha = alpha
        var best = Int.min + 1
        for col in order where board.canDrop(in: col) {
            let score = -negamax(board.dropping(player, in: col), player: 1 - player, depth: depth - 1,
                                 alpha: -beta, beta: -alpha)
            best = max(best, score)
            alpha = max(alpha, score)
            if alpha >= beta { break }
        }
        return best
    }

    /// Heurística: ventanas de 4 con fichas de un solo jugador, más control del centro.
    static func evaluate(_ board: ConnectFourBoard, for player: Int) -> Int {
        var score = 0
        for row in 0..<ConnectFourBoard.rows where board[row, 3] != nil {
            score += board[row, 3] == player ? 4 : -4
        }
        for row in 0..<ConnectFourBoard.rows {
            for col in 0..<ConnectFourBoard.columns {
                for (dr, dc) in ConnectFourBoard.directions {
                    let endR = row + dr * 3, endC = col + dc * 3
                    guard endR >= 0, endR < ConnectFourBoard.rows, endC < ConnectFourBoard.columns else { continue }
                    var mine = 0, theirs = 0
                    for k in 0..<4 {
                        if let p = board[row + dr * k, col + dc * k] {
                            if p == player { mine += 1 } else { theirs += 1 }
                        }
                    }
                    if theirs == 0 {
                        score += [0, 1, 6, 40, 0][mine]
                    } else if mine == 0 {
                        score -= [0, 1, 6, 50, 0][theirs]
                    }
                }
            }
        }
        return score
    }
}
