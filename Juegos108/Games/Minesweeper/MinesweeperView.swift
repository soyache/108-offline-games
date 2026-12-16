import SwiftUI

extension PuzzleLevel {
    /// (filas, columnas, minas) del Buscaminas. Las filas son el lado largo.
    var minesweeperShape: (rows: Int, cols: Int, mines: Int) {
        switch self {
        case .easy: (9, 9, 10)
        case .medium: (16, 12, 30)
        case .hard: (22, 14, 60)
        }
    }

    var minesweeperBase: Int {
        switch self {
        case .easy: 1000
        case .medium: 3000
        case .hard: 6000
        }
    }
}

@MainActor
@Observable
final class MinesweeperGame {
    let session: GameSession
    private(set) var level: PuzzleLevel?
    private(set) var board = MinesweeperBoard(rows: 9, cols: 9, mines: 10)
    private(set) var startDate: Date?
    private(set) var endDate: Date?
    private(set) var isOver = false
    private(set) var banner: (text: String, symbol: String, won: Bool)?
    var flagMode = false

    init(session: GameSession) {
        self.session = session
    }

    func choose(_ level: PuzzleLevel) {
        self.level = level
        let s = level.minesweeperShape
        board = MinesweeperBoard(rows: s.rows, cols: s.cols, mines: s.mines)
    }

    var minesLeft: Int { board.mineCount - board.flagsPlaced }

    func elapsed(at now: Date) -> Int {
        guard let startDate else { return 0 }
        return Int((endDate ?? now).timeIntervalSince(startDate))
    }

    func tap(_ i: Int) {
        if flagMode, board.minesPlaced { flag(i) } else { reveal(i) }
    }

    func reveal(_ i: Int) {
        guard !isOver, !board.cells[i].isFlagged else { return }
        if startDate == nil { startDate = .now }
        let before = board.revealedCount
        board.reveal(i)
        if board.isLost {
            lose()
        } else if board.isWon {
            win()
        } else if board.revealedCount > before {
            Haptics.tap()
        }
    }

    func flag(_ i: Int) {
        guard !isOver, !board.cells[i].isRevealed, board.minesPlaced else { return }
        board.toggleFlag(i)
        Haptics.hit()
    }

    private func win() {
        isOver = true
        endDate = .now
        board.flagAllMines()
        banner = ("¡Despejado!", "checkmark.seal.fill", true)
        Haptics.success()
        let level = level ?? .easy
        let seconds = elapsed(at: .now)
        let perSecond = level == .easy ? 5 : (level == .medium ? 4 : 3)
        let score = max(level.minesweeperBase / 5, level.minesweeperBase - seconds * perSecond)
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            session.finishSolo(score: score)
        }
    }

    private func lose() {
        isOver = true
        endDate = .now
        board.revealAllMines()
        banner = ("¡Boom!", "burst.fill", false)
        Haptics.thud()
        Haptics.error()
        let score = board.cells.filter { $0.isRevealed && !$0.isMine }.count
        Task {
            try? await Task.sleep(for: .milliseconds(1800))
            session.finishSolo(score: score)
        }
    }
}

struct MinesweeperView: View {
    let session: GameSession
    @State private var game: MinesweeperGame
    @AppStorage("puzzle.minesweeper.level") private var lastLevel = PuzzleLevel.easy.rawValue

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: MinesweeperGame(session: session))
    }

    var body: some View {
        if game.level == nil {
            PuzzleLevelPicker(definition: session.definition, details: { level in
                let s = level.minesweeperShape
                return "\(s.cols) × \(s.rows) · \(s.mines) minas"
            }) { level in
                lastLevel = level.rawValue
                withAnimation(.spring(duration: 0.35)) { game.choose(level) }
            }
        } else {
            FoldAwareSplit {
                MinesweeperBoardView(game: game)
                    .padding(12)
            } secondary: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    PuzzleHUD(
                        session: session,
                        stats: [
                            ("Minas", "\(game.minesLeft)"),
                            ("Tiempo", puzzleClock(game.elapsed(at: context.date))),
                            ("Nivel", game.level?.title ?? ""),
                        ],
                        message: "Toca para destapar · mantén presionado para poner bandera"
                    ) {
                        PuzzleActionButton(
                            title: game.flagMode ? "Modo bandera" : "Modo destapar",
                            symbol: game.flagMode ? "flag.fill" : "hand.tap.fill",
                            isOn: game.flagMode,
                            tint: Color(hex: 0xFF5D73)
                        ) {
                            game.flagMode.toggle()
                        }
                    }
                }
            }
            .transition(.opacity)
        }
    }
}

struct MinesweeperBoardView: View {
    let game: MinesweeperGame
    @State private var pressTask: Task<Void, Never>?
    @State private var pressConsumed = false
    @State private var pressStart: CGPoint?

    var body: some View {
        GeometryReader { proxy in
            let board = game.board
            // Gira el tablero para que el lado largo coincida con el lado largo del espacio.
            let transposed = (proxy.size.width > proxy.size.height) != (board.cols > board.rows)
            let dRows = transposed ? board.cols : board.rows
            let dCols = transposed ? board.rows : board.cols
            let cell = floor(min(proxy.size.width / CGFloat(dCols), proxy.size.height / CGFloat(dRows)))
            let size = CGSize(width: cell * CGFloat(dCols), height: cell * CGFloat(dRows))

            ZStack {
                Canvas { ctx, _ in
                    for dr in 0..<dRows {
                        for dc in 0..<dCols {
                            let i = transposed ? board.index(dc, dr) : board.index(dr, dc)
                            let rect = CGRect(x: CGFloat(dc) * cell, y: CGFloat(dr) * cell, width: cell, height: cell)
                                .insetBy(dx: cell * 0.05, dy: cell * 0.05)
                            draw(board.cells[i], index: i, in: rect, ctx: ctx, exploded: board.exploded)
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .contentShape(Rectangle())
                .gesture(press(cell: cell, transposed: transposed, dRows: dRows, dCols: dCols))

                if let banner = game.banner {
                    PuzzleBanner(
                        text: banner.text,
                        symbol: banner.symbol,
                        tint: banner.won ? Color(hex: 0x3DDC97) : Color(hex: 0xFF5D73)
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(duration: 0.35), value: game.banner?.text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Buscaminas. Quedan \(game.minesLeft) minas por marcar.")
        }
    }

    private func press(cell: CGFloat, transposed: Bool, dRows: Int, dCols: Int) -> some Gesture {
        func index(at p: CGPoint) -> Int? {
            let dc = Int(p.x / cell), dr = Int(p.y / cell)
            guard dr >= 0, dr < dRows, dc >= 0, dc < dCols else { return nil }
            return transposed ? game.board.index(dc, dr) : game.board.index(dr, dc)
        }
        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                if pressStart == nil {
                    pressStart = value.startLocation
                    pressConsumed = false
                    let location = value.startLocation
                    pressTask = Task {
                        try? await Task.sleep(for: .milliseconds(380))
                        guard !Task.isCancelled, let i = index(at: location) else { return }
                        pressConsumed = true
                        game.flag(i)
                    }
                } else if let start = pressStart, hypot(value.location.x - start.x, value.location.y - start.y) > cell * 0.6 {
                    pressTask?.cancel()
                }
            }
            .onEnded { value in
                pressTask?.cancel()
                defer { pressStart = nil }
                guard !pressConsumed,
                      hypot(value.translation.width, value.translation.height) < cell * 0.6,
                      let i = index(at: value.startLocation) else { return }
                game.tap(i)
            }
    }

    private func draw(_ c: MinesweeperCell, index: Int, in rect: CGRect, ctx: GraphicsContext, exploded: Int?) {
        let radius = rect.width * 0.18
        let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        if c.isRevealed {
            if c.isMine {
                ctx.fill(path, with: .color(index == exploded ? Color(hex: 0xFF3B5C) : Color.white.opacity(0.14)))
                var mine = ctx.resolve(Image(systemName: "circle.hexagongrid.fill"))
                mine.shading = .color(index == exploded ? .white : Color(hex: 0xFF8A9B))
                ctx.draw(mine, in: rect.insetBy(dx: rect.width * 0.2, dy: rect.height * 0.2))
            } else {
                ctx.fill(path, with: .color(Color.white.opacity(0.06)))
                if c.count > 0 {
                    let text = Text("\(c.count)")
                        .font(.system(size: rect.height * 0.62, weight: .heavy, design: .rounded))
                        .foregroundColor(Self.numberColor(c.count))
                    ctx.draw(text, at: CGPoint(x: rect.midX, y: rect.midY))
                }
            }
        } else {
            ctx.fill(path, with: .linearGradient(
                Gradient(colors: [Color(hex: 0x5E6BFF), Color(hex: 0x3B3FCF)]),
                startPoint: rect.origin,
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
            ))
            ctx.stroke(path, with: .color(.white.opacity(0.18)), lineWidth: 1)
            if c.isFlagged {
                var flag = ctx.resolve(Image(systemName: "flag.fill"))
                flag.shading = .color(Color(hex: 0xFFC733))
                ctx.draw(flag, in: rect.insetBy(dx: rect.width * 0.24, dy: rect.height * 0.22))
            }
        }
    }

    static func numberColor(_ n: Int) -> Color {
        switch n {
        case 1: Color(hex: 0x5AB0FF)
        case 2: Color(hex: 0x3DDC97)
        case 3: Color(hex: 0xFF6B7A)
        case 4: Color(hex: 0xB07CFF)
        case 5: Color(hex: 0xFF9F43)
        case 6: Color(hex: 0x4DE3E3)
        case 7: Color(hex: 0xFFFFFF)
        default: Color(hex: 0xC8C8D8)
        }
    }
}
