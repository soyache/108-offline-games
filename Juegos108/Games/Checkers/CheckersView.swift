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
        // El que empieza juega desde abajo.
        self.board = CheckersBoard(bottom: session.startingPlayerIndex)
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

    func tap(_ square: Int) {
        guard !isOver, !currentIsBot else { return }
        if let move = targets[square] {
            play(move)
        } else if movable.contains(square) {
            selected = selected == square ? nil : square
            Haptics.selection()
        } else if board.squares[square]?.owner == current {
            // Ficha propia sin jugadas (por ejemplo, hay una captura obligatoria en otra).
            selected = nil
            Haptics.error()
        } else {
            selected = nil
        }
    }

    private func play(_ move: CheckersMove) {
        selected = nil
        lastMove = move
        board.apply(move)
        if move.isCapture { Haptics.thud() } else { Haptics.hit() }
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
                try? await Task.sleep(for: .milliseconds(1200))
                session.finish(winner: winner, scores: [board.count(of: 0), board.count(of: 1)])
            }
        } else if board.isDrawByQuietMoves {
            isOver = true
            legal = []
            resultText = "\(CheckersBoard.drawLimit) jugadas sin capturas: empate"
            Task {
                try? await Task.sleep(for: .milliseconds(1200))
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
            try? await Task.sleep(for: .milliseconds(Int.random(in: 550...850)))
            let move = await search.value
            guard !isOver, current == me, board == snapshot, let move else { return }
            // Mostrar qué ficha va a mover antes de moverla.
            selected = move.from
            try? await Task.sleep(for: .milliseconds(300))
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
            .padding(.top, 44)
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
                        .fill(dark ? Color(hex: 0x6B4226) : Color(hex: 0xEBD3A8))
                        .overlay {
                            if let last = game.lastMove, last.path.contains(index) {
                                Rectangle().fill(Theme.accent.opacity(0.22))
                            }
                        }
                        .frame(width: cell, height: cell)
                        .position(x: cell * (CGFloat(col) + 0.5), y: cell * (CGFloat(row) + 0.5))
                }
                // Destinos posibles
                ForEach(Array(targets.keys), id: \.self) { index in
                    Circle()
                        .fill(game.session.players[game.current].color.opacity(0.55))
                        .frame(width: cell * 0.32, height: cell * 0.32)
                        .position(x: cell * (CGFloat(index % 8) + 0.5), y: cell * (CGFloat(index / 8) + 0.5))
                        .transition(.scale)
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
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0x3A2214)))
            .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
            .contentShape(Rectangle())
            .onTapGesture { location in
                let col = Int((location.x - 6) / cell), row = Int((location.y - 6) / cell)
                guard (0..<8).contains(col), (0..<8).contains(row) else { return }
                withAnimation(.spring(duration: 0.3)) { game.tap(row * 8 + col) }
            }
            .animation(.spring(duration: 0.35), value: game.board)
            .animation(.spring(duration: 0.2), value: game.selected)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tablero de Damas")
    }
}

struct CheckersPieceView: View {
    let color: Color
    let isKing: Bool
    let isSelected: Bool
    let isMovable: Bool

    var body: some View {
        ZStack {
            Circle().fill(color.opacity(0.75)).offset(y: 3)
            Circle().fill(color)
            Circle().inset(by: 5).strokeBorder(.black.opacity(0.2), lineWidth: 2)
            Circle().inset(by: 10).strokeBorder(.white.opacity(0.25), lineWidth: 1.5)
            Circle().fill(
                RadialGradient(colors: [.white.opacity(0.4), .clear], center: UnitPoint(x: 0.35, y: 0.3),
                               startRadius: 0, endRadius: 30)
            )
            if isKing {
                Image(systemName: "crown.fill")
                    .resizable()
                    .scaledToFit()
                    .padding(11)
                    .foregroundStyle(Color(hex: 0xFFD23F))
                    .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
                    .transition(.scale)
            }
        }
        .overlay {
            if isSelected {
                Circle().strokeBorder(.white, lineWidth: 3).padding(-3)
            } else if isMovable {
                Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1.5).padding(-2)
            }
        }
        .shadow(color: isSelected ? color : .black.opacity(0.35), radius: isSelected ? 10 : 3, y: 2)
        .scaleEffect(isSelected ? 1.1 : 1)
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.medium))]
    return GameHostView(session: GameSession(definition: CheckersModule.definition, players: players, store: nil))
}
