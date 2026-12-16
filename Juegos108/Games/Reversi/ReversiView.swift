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

    var currentIsBot: Bool { session.players[current].isBot }

    func start() { scheduleBotIfNeeded() }

    func tap(_ index: Int) {
        guard !isOver, !currentIsBot else { return }
        guard legal.contains(index) else {
            if board.cells[index] == nil { Haptics.error() }
            return
        }
        play(index)
    }

    private func play(_ index: Int) {
        board.play(current, at: index)
        lastMove = index
        notice = nil
        Haptics.hit()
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
            try? await Task.sleep(for: .milliseconds(1400))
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
            try? await Task.sleep(for: .milliseconds(Int.random(in: 600...900)))
            let move = await search.value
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
            .padding(.top, 44)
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
                LinearGradient(colors: [Color(hex: 0x1E8A4C), Color(hex: 0x146B39)], startPoint: .top, endPoint: .bottom)
                gridLines(side: side, cell: cell)
                // Puntos guía clásicos
                ForEach([2, 6], id: \.self) { r in
                    ForEach([2, 6], id: \.self) { c in
                        Circle().fill(.black.opacity(0.45))
                            .frame(width: cell * 0.12, height: cell * 0.12)
                            .position(x: cell * CGFloat(c), y: cell * CGFloat(r))
                    }
                }
                if showHints {
                    ForEach(game.legal, id: \.self) { index in
                        Circle()
                            .strokeBorder(game.session.players[game.current].color.opacity(0.7), lineWidth: 2)
                            .frame(width: cell * 0.36, height: cell * 0.36)
                            .position(x: cell * (CGFloat(index % 8) + 0.5), y: cell * (CGFloat(index / 8) + 0.5))
                    }
                }
                ForEach(0..<64, id: \.self) { index in
                    if let owner = game.board.cells[index] {
                        ReversiDisc(color: game.session.players[owner].color, isLast: game.lastMove == index)
                            .frame(width: cell * 0.82, height: cell * 0.82)
                            .position(x: cell * (CGFloat(index % 8) + 0.5), y: cell * (CGFloat(index / 8) + 0.5))
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x3A2214)))
            .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
            .contentShape(Rectangle())
            .onTapGesture { location in
                let col = Int((location.x - 6) / cell), row = Int((location.y - 6) / cell)
                guard (0..<8).contains(col), (0..<8).contains(row) else { return }
                game.tap(row * 8 + col)
            }
            .animation(.spring(duration: 0.35), value: game.board)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tablero de Reversi")
    }

    private func gridLines(side: CGFloat, cell: CGFloat) -> some View {
        Canvas { ctx, size in
            var path = Path()
            for i in 1..<8 {
                let v = cell * CGFloat(i)
                path.move(to: CGPoint(x: v, y: 0)); path.addLine(to: CGPoint(x: v, y: size.height))
                path.move(to: CGPoint(x: 0, y: v)); path.addLine(to: CGPoint(x: size.width, y: v))
            }
            ctx.stroke(path, with: .color(.black.opacity(0.35)), lineWidth: 1.2)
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
        ZStack {
            Circle().fill(.black.opacity(0.35)).offset(y: 2)
            Circle().fill(shown ?? color)
            Circle().fill(
                RadialGradient(colors: [.white.opacity(0.4), .clear], center: UnitPoint(x: 0.35, y: 0.3),
                               startRadius: 0, endRadius: 30)
            )
            if isLast {
                Circle().fill(.white.opacity(0.85)).frame(width: 6, height: 6)
            }
        }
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
