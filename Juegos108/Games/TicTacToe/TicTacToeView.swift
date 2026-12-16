import SwiftUI

/// Estado de una ronda de Gato. Vive en la vista raíz del juego para sobrevivir
/// a los cambios de layout (doblar/desdoblar el iPhone Duo).
@MainActor
@Observable
final class TicTacToeGame {
    let session: GameSession
    private(set) var board = TicTacToeBoard()
    private(set) var current: Int
    private(set) var winningLine: [Int]?
    private(set) var isOver = false
    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()
    /// Quién juega con X (siempre el que empieza la ronda).
    let xPlayer: Int

    init(session: GameSession) {
        self.session = session
        self.current = session.startingPlayerIndex
        self.xPlayer = session.startingPlayerIndex
    }

    func mark(for player: Int) -> String { player == xPlayer ? "X" : "O" }

    var currentIsBot: Bool { session.players[current].isBot }

    func tap(_ index: Int) {
        guard !isOver, !currentIsBot, board.cells[index] == nil else { return }
        place(index)
    }

    func start() {
        scheduleBotIfNeeded()
    }

    private func place(_ index: Int) {
        board.cells[index] = current
        Haptics.hit()
        Sonido.play(.ficha, notas: current == xPlayer ? 0 : 5)
        fx.lanza(casilla: index, columnas: 3, filas: 3, color: session.players[current].color, cantidad: 12, alcance: 0.16)
        if let result = board.winner() {
            isOver = true
            winningLine = result.line
            Sonido.play(.par)
            Impacto.golpe(.medio, color: session.players[result.player].color)
            for i in result.line { fx.lanza(casilla: i, columnas: 3, filas: 3, color: session.players[result.player].color, cantidad: 22, alcance: 0.2) }
            Task {
                guard await session.wait(.milliseconds(1100)) else { return }
                session.finish(winner: result.player)
            }
        } else if board.isFull {
            isOver = true
            Task {
                guard await session.wait(.milliseconds(900)) else { return }
                session.finishDraw()
            }
        } else {
            current = 1 - current
            scheduleBotIfNeeded()
        }
    }

    private func scheduleBotIfNeeded() {
        guard !isOver, let difficulty = session.players[current].botDifficulty else { return }
        let me = current
        let snapshot = board
        Task {
            guard await session.wait(.milliseconds(Int.random(in: 450...750))) else { return }
            guard !isOver, current == me, board == snapshot,
                  let move = TicTacToeAI.move(on: board, me: me, difficulty: difficulty) else { return }
            place(move)
        }
    }
}

struct TicTacToeView: View {
    let session: GameSession
    @State private var game: TicTacToeGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: TicTacToeGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            TicTacToeBoardView(game: game)
                .padding(16)
        } secondary: {
            DuelHUD(
                session: session,
                activeIndex: game.isOver ? nil : game.current,
                detail: { game.mark(for: $0) },
                message: message
            )
            .dejaEspacioSalir()
        }
        .onAppear { game.start() }
    }

    private var message: String {
        if game.isOver {
            if let line = game.winningLine, let p = game.board.cells[line[0]] {
                return "¡Tres en línea de \(session.players[p].name)!"
            }
            return "Tablero lleno"
        }
        let p = session.players[game.current]
        return p.isBot ? "\(p.name) está pensando…" : "Turno de \(p.name)"
    }
}

struct TicTacToeBoardView: View {
    let game: TicTacToeGame

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let cell = side / 3
            ZStack {
                grid(side: side)
                ForEach(0..<9, id: \.self) { index in
                    let row = index / 3, col = index % 3
                    Button {
                        game.tap(index)
                    } label: {
                        ZStack {
                            Color.white.opacity(0.001)
                            if let owner = game.board.cells[index] {
                                MarkView(
                                    mark: game.mark(for: owner),
                                    color: game.session.players[owner].color,
                                    highlighted: game.winningLine?.contains(index) ?? false
                                )
                                .padding(cell * 0.2)
                                .transition(.identity)
                            }
                        }
                        .frame(width: cell, height: cell)
                    }
                    .buttonStyle(.plain)
                    .position(x: cell * (CGFloat(col) + 0.5), y: cell * (CGFloat(row) + 0.5))
                    .accessibilityLabel(accessibility(for: index))
                }
                if let line = game.winningLine, let owner = game.board.cells[line[0]] {
                    WinningLine(from: center(line[0], cell), to: center(line[2], cell))
                        .stroke(.white, style: StrokeStyle(lineWidth: cell * 0.08, lineCap: .square))
                }
            }
            .frame(width: side, height: side)
            .pixelated(max(4, (side / 90).rounded()))
            .frame(width: side, height: side)
            .estallidos(game.fx)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func center(_ index: Int, _ cell: CGFloat) -> CGPoint {
        CGPoint(x: cell * (CGFloat(index % 3) + 0.5), y: cell * (CGFloat(index / 3) + 0.5))
    }

    private func grid(side: CGFloat) -> some View {
        Canvas { ctx, size in
            let w = size.width / 3
            var path = Path()
            for i in 1...2 {
                let x = w * CGFloat(i)
                path.move(to: CGPoint(x: x, y: w * 0.12))
                path.addLine(to: CGPoint(x: x, y: size.height - w * 0.12))
                path.move(to: CGPoint(x: w * 0.12, y: x))
                path.addLine(to: CGPoint(x: size.width - w * 0.12, y: x))
            }
            ctx.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: max(6, side * 0.025), lineCap: .square))
        }
        .frame(width: side, height: side)
    }

    private func accessibility(for index: Int) -> String {
        let pos = "Fila \(index / 3 + 1), columna \(index % 3 + 1)"
        if let owner = game.board.cells[index] {
            return "\(pos): \(game.mark(for: owner)) de \(game.session.players[owner].name)"
        }
        return "\(pos): vacía"
    }
}

/// Una X o una O que se "dibuja" al aparecer.
struct MarkView: View {
    let mark: String
    let color: Color
    var highlighted = false
    @State private var progress: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let lineWidth = proxy.size.width * 0.14
            Group {
                if mark == "X" {
                    XShape()
                        .trim(from: 0, to: progress)
                        .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .square))
                } else {
                    Circle()
                        .inset(by: lineWidth / 2)
                        .trim(from: 0, to: progress)
                        .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .square))
                        .rotationEffect(.degrees(-90))
                }
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 0.2)) { progress = 1 }
        }
    }
}

struct XShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return p
    }
}

struct WinningLine: Shape {
    var from: CGPoint
    var to: CGPoint

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: from)
        p.addLine(to: to)
        return p
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: TicTacToeModule.definition, players: players, store: nil))
}
