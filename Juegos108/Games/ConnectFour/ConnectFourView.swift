import SwiftUI

/// Estado de una ronda de Conecta 4. Vive en la vista raíz para sobrevivir a doblar el iPhone Duo.
@MainActor
@Observable
final class ConnectFourGame {
    let session: GameSession
    private(set) var board = ConnectFourBoard()
    private(set) var current: Int
    private(set) var winningLine: [Int]?
    private(set) var isOver = false
    private(set) var lastDrop: Int?
    private(set) var isThinking = false
    private(set) var moveCount = 0

    init(session: GameSession) {
        self.session = session
        self.current = session.startingPlayerIndex
    }

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()

    var currentIsBot: Bool { session.players[current].isBot }

    func start() { scheduleBotIfNeeded() }

    func tap(column: Int) {
        guard !isOver, !currentIsBot, board.canDrop(in: column) else {
            if !isOver, !currentIsBot {
                Haptics.error()
                Sonido.play(.error)
            }
            return
        }
        drop(in: column)
    }

    private func drop(in column: Int) {
        guard let row = board.drop(current, in: column) else { return }
        lastDrop = ConnectFourBoard.index(row: row, col: column)
        moveCount += 1
        land(cell: ConnectFourBoard.index(row: row, col: column), row: row, color: session.players[current].color)
        if let result = board.winner() {
            isOver = true
            winningLine = result.line
            let color = session.players[result.player].color
            Task {
                guard await session.wait(.milliseconds(300)) else { return }
                Sonido.play(.cuadruple)
                Impacto.golpe(.fuerte, color: color)
                for i in result.line { fx.lanza(casilla: i, columnas: ConnectFourBoard.columns, filas: ConnectFourBoard.rows, color: color, cantidad: 18) }
            }
            Task {
                guard await session.wait(.milliseconds(1300)) else { return }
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

    /// El golpe suena cuando la ficha llega abajo, no cuando sueltas el dedo.
    private func land(cell: Int, row: Int, color: Color) {
        Sonido.play(.voltear, volumen: 0.6)
        Task {
            guard await session.wait(.milliseconds(230)) else { return }
            Haptics.hit()
            Sonido.play(.caida, notas: (ConnectFourBoard.rows - 1 - row) * 2)
            fx.lanza(casilla: cell, columnas: ConnectFourBoard.columns, filas: ConnectFourBoard.rows, color: color, cantidad: 8, alcance: 0.08)
        }
    }

    private func scheduleBotIfNeeded() {
        guard !isOver, let difficulty = session.players[current].botDifficulty else { return }
        let me = current
        let snapshot = board
        isThinking = true
        Task {
            let search = Task.detached(priority: .userInitiated) {
                ConnectFourAI.move(on: snapshot, me: me, difficulty: difficulty)
            }
            guard await session.wait(.milliseconds(Int.random(in: 500...800))) else { return }
            let move = await search.value
            guard await session.wait(.zero) else { return }
            isThinking = false
            guard !isOver, current == me, board == snapshot, let move else { return }
            drop(in: move)
        }
    }
}

struct ConnectFourView: View {
    let session: GameSession
    @State private var game: ConnectFourGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: ConnectFourGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            ConnectFourBoardView(game: game)
                .padding(16)
        } secondary: {
            DuelHUD(
                session: session,
                activeIndex: game.isOver ? nil : game.current,
                message: message
            )
            .dejaEspacioSalir()
        }
        .giraHacia(game.current, en: session, espera: .milliseconds(600))
        .onAppear { game.start() }
    }

    private var message: String {
        if game.isOver {
            if let line = game.winningLine, let p = game.board.cells[line[0]] {
                return "¡Cuatro en línea de \(session.players[p].name)!"
            }
            return "Tablero lleno"
        }
        let p = session.players[game.current]
        return p.isBot ? "\(p.name) está pensando…" : "Turno de \(p.name): toca una columna"
    }
}

struct ConnectFourBoardView: View {
    let game: ConnectFourGame
    @State private var hoverColumn: Int?

    private let cols = ConnectFourBoard.columns
    private let rows = ConnectFourBoard.rows

    var body: some View {
        GeometryReader { proxy in
            // Una fila extra arriba para la ficha "en mano".
            let cell = min(proxy.size.width / CGFloat(cols), proxy.size.height / CGFloat(rows + 1))
            let boardW = cell * CGFloat(cols), boardH = cell * CGFloat(rows)
            VStack(spacing: 0) {
                indicator(cell: cell)
                    .frame(width: boardW, height: cell)
                ZStack(alignment: .topLeading) {
                    // Fichas (detrás del marco perforado).
                    ForEach(0..<(cols * rows), id: \.self) { index in
                        if let owner = game.board.cells[index] {
                            ConnectFourDisc(
                                color: game.session.players[owner].color,
                                highlighted: game.winningLine?.contains(index) ?? false,
                                dimmed: game.winningLine != nil && !(game.winningLine?.contains(index) ?? false)
                            )
                            .frame(width: cell * 0.82, height: cell * 0.82)
                            .position(x: cell * (CGFloat(index % cols) + 0.5), y: cell * (CGFloat(index / cols) + 0.5))
                            .transition(.asymmetric(
                                insertion: .offset(y: -cell * CGFloat(index / cols + 1)).combined(with: .opacity),
                                removal: .opacity))
                        }
                    }
                    ConnectFourFrame(cols: cols, rows: rows)
                        .fill(Arcade.darkBlue, style: FillStyle(eoFill: true))
                    // Aros y borde más claros: así también resaltan las fichas azules.
                    ConnectFourFrame(cols: cols, rows: rows)
                        .stroke(Arcade.blue, lineWidth: max(3, cell * 0.06))
                    if let last = game.lastDrop, game.winningLine == nil {
                        Rectangle()
                            .fill(.white)
                            .frame(width: cell * 0.2, height: cell * 0.2)
                            .position(x: cell * (CGFloat(last % cols) + 0.5), y: cell * (CGFloat(last / cols) + 0.5))
                    }
                }
                .frame(width: boardW, height: boardH)
                .animation(.easeIn(duration: 0.28), value: game.board)
                .pixelated(3)
                .frame(width: boardW, height: boardH)
                .estallidos(game.fx)
                .allowsHitTesting(false)
            }
            // También vale tocar la fila de la ficha en mano.
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in hoverColumn = column(at: value.location.x, cell: cell) }
                    .onEnded { value in
                        let col = column(at: value.location.x, cell: cell)
                        hoverColumn = nil
                        if let col { game.tap(column: col) }
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tablero de Conecta 4")
        .accessibilityActions {
            ForEach(0..<cols, id: \.self) { col in
                Button("Columna \(col + 1)") { game.tap(column: col) }
            }
        }
    }

    private func column(at x: CGFloat, cell: CGFloat) -> Int? {
        let col = Int((x / cell).rounded(.down))
        return (0..<cols).contains(col) ? col : nil
    }

    @ViewBuilder
    private func indicator(cell: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            if !game.isOver, !game.currentIsBot {
                let col = hoverColumn ?? 3
                ConnectFourDisc(color: game.session.players[game.current].color, highlighted: false, dimmed: false)
                    .frame(width: cell * 0.74, height: cell * 0.74)
                    .opacity(hoverColumn == nil ? 0.45 : 1)
                    .pixelated(3)
                    .frame(width: cell * 0.74, height: cell * 0.74)
                    .offset(x: cell * CGFloat(col) + cell * 0.13)
            } else if game.isThinking {
                ArcadeThinking()
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Marco azul con agujeros redondos.
struct ConnectFourFrame: Shape {
    let cols: Int
    let rows: Int

    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        let cell = rect.width / CGFloat(cols)
        let inset = cell * 0.08
        for r in 0..<rows {
            for c in 0..<cols {
                p.addEllipse(in: CGRect(x: CGFloat(c) * cell + inset, y: CGFloat(r) * cell + inset,
                                        width: cell - inset * 2, height: cell - inset * 2))
            }
        }
        return p
    }
}

struct ConnectFourDisc: View {
    let color: Color
    var highlighted: Bool
    var dimmed: Bool

    var body: some View {
        // La línea ganadora parpadea; el resto se apaga.
        TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let blink = Int(timeline.date.timeIntervalSinceReferenceDate * 5) % 2 == 0
            ArcadeDisc(color: color, highlighted: highlighted && blink)
        }
        .opacity(dimmed ? 0.4 : 1)
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: ConnectFourModule.definition, players: players, store: nil))
}
