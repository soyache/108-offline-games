import SwiftUI

/// Estado de una ronda de Damas.
@MainActor
@Observable
final class CheckersGame {
    let session: GameSession
    private(set) var board: CheckersBoard
    private(set) var current: Int
    private(set) var legal: [CheckersMove] = []
    private(set) var selected: Int?
    private(set) var lastMove: CheckersMove?
    private(set) var isOver = false
    private(set) var resultText: String?

    init(session: GameSession) {
        self.session = session
        self.current = session.startingPlayerIndex
        // Contra la computadora tú siempre juegas desde abajo; entre dos, el que empieza.
        let humans = session.players.indices.filter { !session.players[$0].isBot }
        self.board = CheckersBoard(bottom: humans.count == 1 ? humans[0] : session.startingPlayerIndex)
        self.legal = board.legalMoves(for: current)
    }

    var currentIsBot: Bool { session.players[current].isBot }
    var mustCapture: Bool { legal.first?.isCapture ?? false }

    func start() { scheduleBotIfNeeded() }

    /// Casillas destino de la ficha seleccionada.
    var targets: [Int: CheckersMove] {
        guard let selected else { return [:] }
        var result: [Int: CheckersMove] = [:]
        for move in legal where move.from == selected {
            // Si dos capturas terminan igual, nos quedamos con la que come más.
            if let existing = result[move.to], existing.captured.count >= move.captured.count { continue }
            result[move.to] = move
        }
        return result
    }

    /// Fichas que se pueden mover este turno (para resaltarlas).
    var movable: Set<Int> { Set(legal.map(\.from)) }

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()

    func tap(_ square: Int) {
        guard !isOver, !currentIsBot else { return }
        if let move = targets[square] {
            play(move)
        } else if movable.contains(square) {
            selected = selected == square ? nil : square
            Haptics.selection()
            Sonido.play(.seleccion)
        } else if board.squares[square]?.owner == current {
            // Ficha propia sin jugadas (por ejemplo, hay una captura obligatoria en otra).
            selected = nil
            Haptics.error()
            Sonido.play(.error)
        } else {
            selected = nil
        }
    }

    private func play(_ move: CheckersMove) {
        selected = nil
        lastMove = move
        let before = board.squares
        board.apply(move)
        let captured = before.indices.filter { before[$0]?.owner == 1 - current && board.squares[$0] == nil }
        if move.isCapture {
            Haptics.thud()
            Sonido.racha(.captura, veces: captured.count, cada: .milliseconds(110), sube: 4, volumen: 1)
            Impacto.golpe(captured.count > 1 ? .fuerte : .medio)
            for i in captured { fx.lanza(casilla: i, columnas: 8, filas: 8, color: session.players[1 - current].color, cantidad: 24) }
        } else {
            Haptics.hit()
            Sonido.play(.ficha)
        }
        // ¿Se coronó en esta jugada?
        if let from = before[move.from], !from.isKing, let end = move.path.last, board.squares[end]?.isKing == true {
            Sonido.play(.corona)
            fx.lanza(casilla: end, columnas: 8, filas: 8, color: Arcade.yellow, cantidad: 26, alcance: 0.18)
        }
        let next = 1 - current
        let nextMoves = board.legalMoves(for: next)
        if nextMoves.isEmpty {
            isOver = true
            legal = []
            resultText = board.count(of: next) == 0
                ? "¡\(session.players[current].name) capturó todas las fichas!"
                : "\(session.players[next].name) se quedó sin movimientos"
            let winner = current
            Task {
                guard await session.wait(.milliseconds(1200)) else { return }
                session.finish(winner: winner, scores: [board.count(of: 0), board.count(of: 1)])
            }
        } else if board.isDrawByQuietMoves {
            isOver = true
            legal = []
            resultText = "\(CheckersBoard.drawLimit) jugadas sin avance: empate"
            Task {
                guard await session.wait(.milliseconds(1200)) else { return }
                session.finishDraw()
            }
        } else {
            current = next
            legal = nextMoves
            scheduleBotIfNeeded()
        }
    }

    private func scheduleBotIfNeeded() {
        guard !isOver, let difficulty = session.players[current].botDifficulty else { return }
        let me = current
        let snapshot = board
        Task {
            let search = Task.detached(priority: .userInitiated) {
                CheckersAI.move(on: snapshot, me: me, difficulty: difficulty)
            }
            guard await session.wait(.milliseconds(Int.random(in: 550...850))) else { return }
            let move = await search.value
            guard await session.wait(.zero) else { return }
            guard !isOver, current == me, board == snapshot, let move else { return }
            // Mostrar qué ficha va a mover antes de moverla.
            selected = move.from
            guard await session.wait(.milliseconds(300)) else { return }
            guard !isOver, current == me, board == snapshot else { return }
            play(move)
        }
    }
}

struct CheckersView: View {
    let session: GameSession
    @State private var game: CheckersGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: CheckersGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            CheckersBoardView(game: game)
                .padding(14)
        } secondary: {
            DuelHUD(
                session: session,
                activeIndex: game.isOver ? nil : game.current,
                detail: { "\(game.board.count(of: $0))" },
                caption: { _ in "fichas" },
                message: message
            )
            .dejaEspacioSalir()
        }
        .onAppear { game.start() }
    }

    private var message: String {
        if let text = game.resultText { return text }
        let p = session.players[game.current]
        if p.isBot { return "\(p.name) está pensando…" }
        return game.mustCapture ? "\(p.name): ¡captura obligatoria!" : "Turno de \(p.name)"
    }
}

struct CheckersBoardView: View {
    let game: CheckersGame

    var body: some View {
        GeometryReader { proxy in
            let side = max(0, min(proxy.size.width, proxy.size.height) - 12)
            let cell = side / 8
            let targets = game.targets
            let movable = game.isOver || game.currentIsBot ? [] : game.movable
            ZStack(alignment: .topLeading) {
                // Casillas
                ForEach(0..<64, id: \.self) { index in
                    let row = index / 8, col = index % 8
                    let dark = CheckersBoard.isDark(row: row, col: col)
                    Rectangle()
                        .fill(dark ? Color.black : Arcade.darkBlue)
                        .overlay {
                            if let last = game.lastMove, last.path.contains(index) {
                                Rectangle().strokeBorder(Arcade.yellow, lineWidth: 3)
                            }
                        }
                        .frame(width: cell, height: cell)
                        .position(x: cell * (CGFloat(col) + 0.5), y: cell * (CGFloat(row) + 0.5))
                }
                // Destinos posibles
                ForEach(Array(targets.keys), id: \.self) { index in
                    Rectangle()
                        .fill(game.session.players[game.current].color)
                        .frame(width: cell * 0.3, height: cell * 0.3)
                        .position(x: cell * (CGFloat(index % 8) + 0.5), y: cell * (CGFloat(index / 8) + 0.5))
                        .transition(.identity)
                }
                // Fichas (identidad estable: se deslizan al moverse)
                ForEach(game.board.placedPieces) { placed in
                    let index = placed.square
                    CheckersPieceView(
                        color: game.session.players[placed.piece.owner].color,
                        isKing: placed.piece.isKing,
                        isSelected: game.selected == index,
                        isMovable: movable.contains(index)
                    )
                    .frame(width: cell * 0.8, height: cell * 0.8)
                    .position(x: cell * (CGFloat(index % 8) + 0.5), y: cell * (CGFloat(index / 8) + 0.5))
                    .transition(.identity)
                }
            }
            .frame(width: side, height: side)
            .clipped()
            .animation(.linear(duration: 0.2), value: game.board)
            .pixelated(3)
            .frame(width: side, height: side)
            .estallidos(game.fx)
            .allowsHitTesting(false)
            .padding(6)
            .background(Arcade.blue)
            .contentShape(Rectangle())
            .onTapGesture { location in
                let col = Int((location.x - 6) / cell), row = Int((location.y - 6) / cell)
                guard (0..<8).contains(col), (0..<8).contains(row) else { return }
                game.tap(row * 8 + col)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .boardAccessibility("Tablero de Damas", rows: 8, columns: 8) { index in
            guard let piece = game.board.squares[index] else { return game.targets[index] == nil ? "vacía" : "destino posible" }
            let mark = game.selected == index ? ", elegida" : (game.movable.contains(index) && !game.currentIsBot ? ", se puede mover" : "")
            return "\(piece.isKing ? "dama" : "ficha") de \(game.session.players[piece.owner].name)\(mark)"
        } action: { game.tap($0) }
    }
}

struct CheckersPieceView: View {
    let color: Color
    let isKing: Bool
    let isSelected: Bool
    let isMovable: Bool

    var body: some View {
        ZStack {
            ArcadeDisc(color: color, ring: !isKing, highlighted: isSelected)
            if isKing {
                // Proporcional: la ficha mide distinto con el Duo cerrado y abierto.
                GeometryReader { p in PixelSprite(rows: Self.crown).padding(p.size.width * 0.2) }
            }
        }
        .overlay {
            if isMovable, !isSelected {
                Circle().strokeBorder(.white, lineWidth: 3).padding(-3)
            }
        }
    }

    private static let crown = [
        "K.KK.KK.K",
        "KWKWWWKWK",
        "KWWWWWWWK",
        "KWWWWWWWK",
        "KWWWWWWWK",
        "KKKKKKKKK",
    ]
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.medium))]
    return GameHostView(session: GameSession(definition: CheckersModule.definition, players: players, store: nil))
}
