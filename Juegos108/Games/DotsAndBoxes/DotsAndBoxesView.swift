import SwiftUI

/// Estado de una ronda de Puntos y cajas.
@MainActor
@Observable
final class DotsAndBoxesGame {
    let session: GameSession
    private(set) var board = DotsAndBoxesBoard(n: 5)
    private(set) var current: Int
    private(set) var lastLine: Int?
    private(set) var isOver = false
    private(set) var bonusTurn = false

    init(session: GameSession) {
        self.session = session
        self.current = session.startingPlayerIndex
    }

    var currentIsBot: Bool { session.players[current].isBot }

    func start() { scheduleBotIfNeeded() }

    func tap(line: Int) {
        guard !isOver, !currentIsBot, board.lines[line] == nil else { return }
        draw(line)
    }

    private func draw(_ line: Int) {
        let closed = board.draw(line, by: current)
        lastLine = line
        if closed.isEmpty {
            Haptics.tap()
        } else {
            Haptics.success()
        }
        if board.isOver {
            isOver = true
            let a = board.score(of: 0), b = board.score(of: 1)
            Task {
                try? await Task.sleep(for: .milliseconds(1200))
                if a == b {
                    session.finishDraw(scores: [a, b])
                } else {
                    session.finish(winner: a > b ? 0 : 1, scores: [a, b])
                }
            }
            return
        }
        if closed.isEmpty {
            current = 1 - current
            bonusTurn = false
        } else {
            bonusTurn = true
        }
        scheduleBotIfNeeded()
    }

    private func scheduleBotIfNeeded() {
        guard !isOver, let difficulty = session.players[current].botDifficulty else { return }
        let me = current
        let snapshot = board
        Task {
            let search = Task.detached(priority: .userInitiated) {
                DotsAndBoxesAI.move(on: snapshot, me: me, difficulty: difficulty)
            }
            // Más rápido cuando está tomando una cadena de cuadros.
            try? await Task.sleep(for: .milliseconds(bonusTurn ? 380 : Int.random(in: 550...800)))
            let move = await search.value
            guard !isOver, current == me, board == snapshot, let move else { return }
            draw(move)
        }
    }
}

struct DotsAndBoxesView: View {
    let session: GameSession
    @State private var game: DotsAndBoxesGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: DotsAndBoxesGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            DotsAndBoxesBoardView(game: game)
                .padding(18)
        } secondary: {
            DuelHUD(
                session: session,
                activeIndex: game.isOver ? nil : game.current,
                detail: { "\(game.board.score(of: $0))" },
                caption: { _ in "cuadros" },
                message: message
            )
            .padding(.top, 44)
        }
        .onAppear { game.start() }
    }

    private var message: String {
        if game.isOver {
            let a = game.board.score(of: 0), b = game.board.score(of: 1)
            if a == b { return "Empate a \(a)" }
            return "¡\(session.players[a > b ? 0 : 1].name) gana \(max(a, b)) a \(min(a, b))!"
        }
        let p = session.players[game.current]
        if game.bonusTurn { return "¡Cuadro! \(p.name) vuelve a jugar" }
        return p.isBot ? "\(p.name) está pensando…" : "Turno de \(p.name): traza una línea"
    }
}

struct DotsAndBoxesBoardView: View {
    let game: DotsAndBoxesGame

    var body: some View {
        GeometryReader { proxy in
            let n = game.board.n
            // Margen para que los puntos y líneas del borde no se corten en el Canvas.
            let margin: CGFloat = 16
            let side = max(1, min(proxy.size.width, proxy.size.height) - margin * 2)
            let cell = side / CGFloat(n)
            // Copias locales: el Canvas dibuja fuera del seguimiento de Observation.
            let board = game.board
            let lastLine = game.lastLine
            let colors = game.session.players.map(\.color)
            ZStack(alignment: .topLeading) {
                // Cuadros cerrados
                ForEach(0..<(n * n), id: \.self) { box in
                    if let owner = game.board.boxes[box] {
                        let player = game.session.players[owner]
                        RoundedRectangle(cornerRadius: cell * 0.12, style: .continuous)
                            .fill(player.color.opacity(0.35))
                            .overlay(
                                Text(String(player.name.prefix(1)).uppercased())
                                    .font(Theme.titleFont(cell * 0.4))
                                    .foregroundStyle(player.color)
                            )
                            .frame(width: cell * 0.84, height: cell * 0.84)
                            .position(x: cell * (CGFloat(box % n) + 0.5), y: cell * (CGFloat(box / n) + 0.5))
                            .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                // Líneas
                Canvas { ctx, _ in
                    ctx.translateBy(x: margin, y: margin)
                    for line in board.lines.indices {
                        let ((r1, c1), (r2, c2)) = board.endpoints(line)
                        var path = Path()
                        path.move(to: CGPoint(x: CGFloat(c1) * cell, y: CGFloat(r1) * cell))
                        path.addLine(to: CGPoint(x: CGFloat(c2) * cell, y: CGFloat(r2) * cell))
                        if let owner = board.lines[line] {
                            let color = colors[owner]
                            let width = max(4, cell * 0.09)
                            if line == lastLine {
                                ctx.stroke(path, with: .color(color.opacity(0.45)),
                                           style: StrokeStyle(lineWidth: width * 2.4, lineCap: .round))
                            }
                            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
                        } else {
                            ctx.stroke(path, with: .color(.white.opacity(0.08)),
                                       style: StrokeStyle(lineWidth: max(2, cell * 0.03), lineCap: .round, dash: [3, 6]))
                        }
                    }
                    // Puntos
                    let r = max(4, cell * 0.07)
                    for row in 0...n {
                        for col in 0...n {
                            let p = CGPoint(x: CGFloat(col) * cell, y: CGFloat(row) * cell)
                            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                                     with: .color(.white))
                        }
                    }
                }
                .frame(width: side + margin * 2, height: side + margin * 2)
                .offset(x: -margin, y: -margin)
                .allowsHitTesting(false)
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle().inset(by: -cell * 0.3))
            .onTapGesture { location in
                if let line = nearestFreeLine(to: location, cell: cell) {
                    withAnimation(.spring(duration: 0.3)) { game.tap(line: line) }
                }
            }
            .animation(.spring(duration: 0.3), value: game.board)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tablero de Puntos y cajas")
    }

    /// La línea libre cuyo centro está más cerca del toque (si está razonablemente cerca).
    private func nearestFreeLine(to point: CGPoint, cell: CGFloat) -> Int? {
        var best: (line: Int, distance: CGFloat)?
        for line in game.board.freeLines {
            let ((r1, c1), (r2, c2)) = game.board.endpoints(line)
            let mid = CGPoint(x: CGFloat(c1 + c2) / 2 * cell, y: CGFloat(r1 + r2) / 2 * cell)
            let d = hypot(point.x - mid.x, point.y - mid.y)
            if d < (best?.distance ?? .infinity) { best = (line, d) }
        }
        guard let best, best.distance < cell * 0.5 else { return nil }
        return best.line
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: DotsAndBoxesModule.definition, players: players, store: nil))
}
