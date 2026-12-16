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

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()
    /// Cuadros cerrados en este turno: cada uno suena más agudo.
    @ObservationIgnored private var chain = 0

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
            Sonido.play(.trazo, notas: current == 0 ? 0 : 3)
            chain = 0
        } else {
            Haptics.success()
            Sonido.play(.caja, notas: min(12, chain * 2))
            chain += closed.count
            Impacto.golpe(closed.count > 1 ? .medio : .leve)
            for box in closed { fx.lanza(casilla: box, columnas: board.n, filas: board.n, color: session.players[current].color, cantidad: 20, alcance: 0.15) }
        }
        if board.isOver {
            isOver = true
            let a = board.score(of: 0), b = board.score(of: 1)
            Task {
                guard await session.wait(.milliseconds(1200)) else { return }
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
            guard await session.wait(.milliseconds(bonusTurn ? 380 : Int.random(in: 550...800))) else { return }
            let move = await search.value
            guard await session.wait(.zero) else { return }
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
            .dejaEspacioSalir()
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
                        Rectangle()
                            .fill(player.color.opacity(0.4))
                            .overlay(
                                Text(String(player.name.prefix(1)).uppercased())
                                    .font(Theme.titleFont(cell * 0.4))
                                    .foregroundStyle(.white)
                            )
                            .frame(width: cell * 0.84, height: cell * 0.84)
                            .position(x: cell * (CGFloat(box % n) + 0.5), y: cell * (CGFloat(box / n) + 0.5))
                            .transition(.identity)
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
                            let width = max(6, cell * 0.1)
                            if line == lastLine {
                                ctx.stroke(path, with: .color(.white),
                                           style: StrokeStyle(lineWidth: width * 1.9, lineCap: .square))
                            }
                            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .square))
                        } else {
                            ctx.stroke(path, with: .color(Arcade.gray.opacity(0.7)),
                                       style: StrokeStyle(lineWidth: 3, dash: [6, 6]))
                        }
                    }
                    // Puntos
                    let r = max(6, cell * 0.08)
                    for row in 0...n {
                        for col in 0...n {
                            let p = CGPoint(x: CGFloat(col) * cell, y: CGFloat(row) * cell)
                            ctx.fill(Path(CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                                     with: .color(.white))
                        }
                    }
                }
                .frame(width: side + margin * 2, height: side + margin * 2)
                .pixelated(3)
                .frame(width: side + margin * 2, height: side + margin * 2)
                .offset(x: -margin, y: -margin)
                .allowsHitTesting(false)
            }
            // Alineado arriba a la izquierda: centrado, el dibujo quedaba corrido respecto a los toques.
            .frame(width: side, height: side, alignment: .topLeading)
            .estallidos(game.fx)
            .contentShape(Rectangle().inset(by: -cell * 0.3))
            .onTapGesture { location in
                if let line = nearestFreeLine(to: location, cell: cell) {
                    game.tap(line: line)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tablero de Puntos y cajas")
        .accessibilityChildren {
            // Una línea libre por elemento: se recorren y se trazan con VoiceOver.
            VStack {
                ForEach(game.board.freeLines, id: \.self) { line in
                    let ((r1, c1), (r2, _)) = game.board.endpoints(line)
                    Rectangle()
                        .accessibilityElement()
                        .accessibilityLabel("Línea \(r1 == r2 ? "horizontal" : "vertical"), fila \(r1 + 1), columna \(c1 + 1)")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { game.tap(line: line) }
                }
            }
        }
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
