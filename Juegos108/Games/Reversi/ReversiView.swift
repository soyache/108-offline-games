import SwiftUI

/// Estado de una ronda de Reversi.
@MainActor
@Observable
final class ReversiGame {
    let session: GameSession
    private(set) var board: ReversiBoard
    private(set) var current: Int
    private(set) var legal: [Int] = []
    private(set) var lastMove: Int?
    private(set) var isOver = false
    private(set) var notice: String?

    init(session: GameSession) {
        self.session = session
        self.current = session.startingPlayerIndex
        self.board = ReversiBoard(first: session.startingPlayerIndex)
        self.legal = board.legalMoves(for: current)
    }

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()

    var currentIsBot: Bool { session.players[current].isBot }

    func start() { scheduleBotIfNeeded() }

    func tap(_ index: Int) {
        guard !isOver, !currentIsBot else { return }
        guard legal.contains(index) else {
            if board.cells[index] == nil {
                Haptics.error()
                Sonido.play(.error)
            }
            return
        }
        play(index)
    }

    private func play(_ index: Int) {
        let before = board.cells
        board.play(current, at: index)
        lastMove = index
        notice = nil
        Haptics.hit()
        Sonido.play(.ficha)
        let flipped = before.indices.filter { before[$0] == 1 - current && board.cells[$0] == current }
        Sonido.racha(.voltear, veces: flipped.count)
        let color = session.players[current].color
        for i in flipped { fx.lanza(casilla: i, columnas: 8, filas: 8, color: color, cantidad: 6, alcance: 0.07) }
        if flipped.count >= 6 { Impacto.golpe(.medio, color: color) }
        advance()
    }

    private func advance() {
        let next = 1 - current
        if board.hasMove(for: next) {
            current = next
            legal = board.legalMoves(for: current)
            scheduleBotIfNeeded()
        } else if board.hasMove(for: current) {
            notice = "\(session.players[next].name) no puede jugar y pasa"
            Haptics.selection()
            Sonido.play(.atajada, volumen: 0.6)
            legal = board.legalMoves(for: current)
            scheduleBotIfNeeded()
        } else {
            finish()
        }
    }

    private func finish() {
        isOver = true
        legal = []
        let a = board.count(of: 0), b = board.count(of: 1)
        Task {
            guard await session.wait(.milliseconds(1400)) else { return }
            if a == b {
                session.finishDraw(scores: [a, b])
            } else {
                session.finish(winner: a > b ? 0 : 1, scores: [a, b])
            }
        }
    }

    private func scheduleBotIfNeeded() {
        guard !isOver, let difficulty = session.players[current].botDifficulty else { return }
        let me = current
        let snapshot = board
        Task {
            let search = Task.detached(priority: .userInitiated) {
                ReversiAI.move(on: snapshot, me: me, difficulty: difficulty)
            }
            guard await session.wait(.milliseconds(Int.random(in: 600...900))) else { return }
            let move = await search.value
            guard await session.wait(.zero) else { return }
            guard !isOver, current == me, board == snapshot, let move else { return }
            play(move)
        }
    }
}

struct ReversiView: View {
    let session: GameSession
    @State private var game: ReversiGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: ReversiGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            ReversiBoardView(game: game)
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
        if game.isOver {
            let a = game.board.count(of: 0), b = game.board.count(of: 1)
            if a == b { return "Empate a \(a)" }
            return "¡\(session.players[a > b ? 0 : 1].name) gana \(max(a, b)) a \(min(a, b))!"
        }
        if let notice = game.notice { return notice }
        let p = session.players[game.current]
        return p.isBot ? "\(p.name) está pensando…" : "Turno de \(p.name)"
    }
}

struct ReversiBoardView: View {
    let game: ReversiGame

    var body: some View {
        GeometryReader { proxy in
            let side = max(0, min(proxy.size.width, proxy.size.height) - 12)
            let cell = side / 8
            let showHints = !game.isOver && !game.currentIsBot
            ZStack(alignment: .topLeading) {
                Arcade.darkGreen
                gridLines(side: side, cell: cell)
                // Puntos guía clásicos
                ForEach([2, 6], id: \.self) { r in
                    ForEach([2, 6], id: \.self) { c in
                        Rectangle().fill(.black)
                            .frame(width: max(9, cell * 0.2), height: max(9, cell * 0.2))
                            .position(x: cell * CGFloat(c), y: cell * CGFloat(r))
                    }
                }
                if showHints {
                    ForEach(game.legal, id: \.self) { index in
                        Circle()
                            .strokeBorder(game.session.players[game.current].color, lineWidth: 3)
                            .frame(width: cell * 0.36, height: cell * 0.36)
                            .position(x: cell * (CGFloat(index % 8) + 0.5), y: cell * (CGFloat(index / 8) + 0.5))
                    }
                }
                ForEach(0..<64, id: \.self) { index in
                    if let owner = game.board.cells[index] {
                        ReversiDisc(color: game.session.players[owner].color, isLast: game.lastMove == index)
                            .frame(width: cell * 0.82, height: cell * 0.82)
                            .position(x: cell * (CGFloat(index % 8) + 0.5), y: cell * (CGFloat(index / 8) + 0.5))
                            .transition(.identity)
                    }
                }
            }
            .frame(width: side, height: side)
            .clipped()
            .animation(.easeOut(duration: 0.15), value: game.board)
            .pixelated(3)
            .frame(width: side, height: side)
            .estallidos(game.fx)
            .allowsHitTesting(false)
            .padding(6)
            .background(Arcade.green)
            .contentShape(Rectangle())
            .onTapGesture { location in
                let col = Int((location.x - 6) / cell), row = Int((location.y - 6) / cell)
                guard (0..<8).contains(col), (0..<8).contains(row) else { return }
                game.tap(row * 8 + col)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .boardAccessibility("Tablero de Reversi", rows: 8, columns: 8) { index in
            if let owner = game.board.cells[index] { return "ficha de \(game.session.players[owner].name)" }
            return game.legal.contains(index) && !game.currentIsBot ? "vacía, puedes jugar aquí" : "vacía"
        } action: { game.tap($0) }
    }

    private func gridLines(side: CGFloat, cell: CGFloat) -> some View {
        Canvas { ctx, size in
            var path = Path()
            for i in 1..<8 {
                let v = cell * CGFloat(i)
                path.move(to: CGPoint(x: v, y: 0)); path.addLine(to: CGPoint(x: v, y: size.height))
                path.move(to: CGPoint(x: 0, y: v)); path.addLine(to: CGPoint(x: size.width, y: v))
            }
            ctx.stroke(path, with: .color(.black), lineWidth: 3)
        }
        .frame(width: side, height: side)
    }
}

/// Ficha que "gira" (se aplana y cambia de color) al voltearse.
struct ReversiDisc: View {
    let color: Color
    let isLast: Bool
    @State private var shown: Color?
    @State private var flip: CGFloat = 1

    var body: some View {
        ArcadeDisc(color: shown ?? color, highlighted: isLast)
        .scaleEffect(x: flip, y: 1)
        .onAppear { shown = color }
        .onChange(of: color) { _, newColor in
            withAnimation(.easeIn(duration: 0.12)) { flip = 0.05 } completion: {
                shown = newColor
                withAnimation(.easeOut(duration: 0.14)) { flip = 1 }
            }
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: ReversiModule.definition, players: players, store: nil))
}
