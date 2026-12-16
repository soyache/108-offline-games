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
    private var moveCount = 0

    init(session: GameSession) {
        self.session = session
        self.current = session.startingPlayerIndex
    }

    var currentIsBot: Bool { session.players[current].isBot }

    func start() { scheduleBotIfNeeded() }

    func tap(column: Int) {
        guard !isOver, !currentIsBot, board.canDrop(in: column) else {
            if !isOver, !currentIsBot { Haptics.error() }
            return
        }
        drop(in: column)
    }

    private func drop(in column: Int) {
        guard let row = board.drop(current, in: column) else { return }
        lastDrop = ConnectFourBoard.index(row: row, col: column)
        moveCount += 1
        Haptics.hit()
        if let result = board.winner() {
            isOver = true
            winningLine = result.line
            Task {
                try? await Task.sleep(for: .milliseconds(1300))
                session.finish(winner: result.player)
            }
        } else if board.isFull {
            isOver = true
            Task {
                try? await Task.sleep(for: .milliseconds(900))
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
        isThinking = true
        Task {
            let search = Task.detached(priority: .userInitiated) {
                ConnectFourAI.move(on: snapshot, me: me, difficulty: difficulty)
            }
            try? await Task.sleep(for: .milliseconds(Int.random(in: 500...800)))
            let move = await search.value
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
            .padding(.top, 44)
        }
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
                            .frame(width: cell * 0.84, height: cell * 0.84)
                            .position(x: cell * (CGFloat(index % cols) + 0.5), y: cell * (CGFloat(index / cols) + 0.5))
                            .transition(.asymmetric(
                                insertion: .offset(y: -cell * CGFloat(index / cols + 1)).combined(with: .opacity),
                                removal: .opacity))
                        }
                    }
                    ConnectFourFrame(cols: cols, rows: rows)
                        .fill(
                            LinearGradient(colors: [Color(hex: 0x3B78FF), Color(hex: 0x1D45B8)],
                                           startPoint: .top, endPoint: .bottom),
                            style: FillStyle(eoFill: true)
                        )
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 6)
                        .allowsHitTesting(false)
                }
                .frame(width: boardW, height: boardH)
                .animation(.interpolatingSpring(stiffness: 220, damping: 18), value: game.board)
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
            }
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
        let col = Int(x / cell)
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
                    .offset(x: cell * CGFloat(col) + cell * 0.13)
                    .animation(.spring(duration: 0.2), value: hoverColumn)
            } else if game.isThinking {
                ProgressView().tint(.white)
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
        var p = Path(roundedRect: rect, cornerRadius: rect.width * 0.04)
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
        ZStack {
            Circle().fill(color)
            Circle().fill(
                RadialGradient(colors: [.white.opacity(0.45), .clear], center: UnitPoint(x: 0.35, y: 0.3),
                               startRadius: 0, endRadius: 40)
            )
            Circle().inset(by: 4).strokeBorder(.black.opacity(0.18), lineWidth: 3)
        }
        .shadow(color: highlighted ? color : .clear, radius: highlighted ? 12 : 0)
        .scaleEffect(highlighted ? 1.06 : 1)
        .opacity(dimmed ? 0.55 : 1)
        .animation(.spring(duration: 0.4, bounce: 0.5), value: highlighted)
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: ConnectFourModule.definition, players: players, store: nil))
}
