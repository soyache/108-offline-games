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

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()

    var minesLeft: Int { board.mineCount - board.flagsPlaced }

    func elapsed(at now: Date) -> Int {
        guard let startDate else { return 0 }
        return Int(session.activeTime(from: startDate, to: endDate ?? now))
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
            // Una casilla hace un toque; un hueco grande suena a cascada.
            let opened = board.revealedCount - before
            Sonido.racha(.revelar, veces: opened == 1 ? 1 : min(10, 3 + opened / 4), cada: .milliseconds(40))
        }
    }

    func flag(_ i: Int) {
        guard !isOver, !board.cells[i].isRevealed, board.minesPlaced else { return }
        board.toggleFlag(i)
        Haptics.hit()
        Sonido.play(.bandera, notas: board.cells[i].isFlagged ? 0 : -5)
    }

    private func win() {
        isOver = true
        endDate = .now
        board.flagAllMines()
        banner = ("¡Despejado!", "checkmark.seal.fill", true)
        Haptics.success()
        Sonido.play(.nivel)
        Impacto.golpe(.medio, color: Arcade.green)
        let level = level ?? .easy
        let seconds = elapsed(at: .now)
        let perSecond = level == .easy ? 5 : (level == .medium ? 4 : 3)
        let score = max(level.minesweeperBase / 5, level.minesweeperBase - seconds * perSecond)
        Task {
            guard await session.wait(.milliseconds(1500)) else { return }
            session.finishSolo(score: score, level: level.rawValue)
        }
    }

    private func lose() {
        isOver = true
        endDate = .now
        board.revealAllMines()
        banner = ("¡Boom!", "burst.fill", false)
        Haptics.thud()
        Haptics.error()
        Sonido.play(.explosionGrande)
        Impacto.golpe(.fuerte, color: Arcade.red)
        let score = board.cells.filter { $0.isRevealed && !$0.isMine }.count
        Task {
            guard await session.wait(.milliseconds(1800)) else { return }
            session.finishSolo(score: score, level: level?.rawValue)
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
                withAnimation(.linear(duration: 0.14)) { game.choose(level) }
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
                        message: "Toca para destapar · mantén presionado para poner bandera",
                        level: game.level,
                        actions: [
                            AccionBarra(
                                titulo: game.flagMode ? "Modo bandera" : "Modo destapar",
                                simbolo: game.flagMode ? "flag.fill" : "hand.tap.fill",
                                corto: game.flagMode ? "Bandera" : "Destapar",
                                color: Arcade.red,
                                encendido: game.flagMode
                            ) { game.flagMode.toggle() },
                        ]
                    )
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
                                .insetBy(dx: 1, dy: 1)
                            draw(board.cells[i], index: i, in: rect, ctx: ctx, exploded: board.exploded)
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .contentShape(Rectangle())
                .estallidos(game.fx)
                .task(id: board.exploded) {
                    guard let first = board.exploded else { return }
                    func spot(_ i: Int) -> (x: Int, y: Int) {
                        let r = i / board.cols, c = i % board.cols
                        return transposed ? (r, c) : (c, r)
                    }
                    // Revienta la que pisaste y luego las demás, de la más cercana a la más lejana.
                    let origin = spot(first)
                    let mines = board.cells.indices.filter { board.cells[$0].isMine }.sorted {
                        let a = spot($0), b = spot($1)
                        return hypot(Double(a.x - origin.x), Double(a.y - origin.y)) < hypot(Double(b.x - origin.x), Double(b.y - origin.y))
                    }
                    for (k, mine) in mines.prefix(14).enumerated() {
                        let p = spot(mine)
                        game.fx.lanza(casilla: p.y * dCols + p.x, columnas: dCols, filas: dRows, color: k == 0 ? Arcade.yellow : Arcade.red, cantidad: k == 0 ? 40 : 14, alcance: k == 0 ? 0.28 : 0.12)
                        if k > 0 { Sonido.play(.explosion, notas: k, volumen: 0.4) }
                        try? await Task.sleep(for: .milliseconds(k == 0 ? 220 : 70))
                        if Task.isCancelled { return }
                    }
                }
                .gesture(press(cell: cell, transposed: transposed, dRows: dRows, dCols: dCols))

                if let banner = game.banner {
                    PuzzleBanner(
                        text: banner.text,
                        symbol: banner.symbol,
                        tint: banner.won ? Arcade.green : Arcade.red
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.linear(duration: 0.14), value: game.banner?.text)
            .boardAccessibility("Buscaminas. Quedan \(game.minesLeft) minas por marcar.", rows: dRows, columns: dCols) { shown in
                spoken(board.cells[boardIndex(shown, transposed: transposed, dCols: dCols)])
            } action: { shown in
                game.tap(boardIndex(shown, transposed: transposed, dCols: dCols))
            }
        }
    }

    private func boardIndex(_ shown: Int, transposed: Bool, dCols: Int) -> Int {
        let r = shown / dCols, c = shown % dCols
        return transposed ? game.board.index(c, r) : game.board.index(r, c)
    }

    private func spoken(_ c: MinesweeperCell) -> String {
        if c.isRevealed { return c.isMine ? "mina" : (c.count == 0 ? "vacía" : "\(c.count)") }
        return c.isFlagged ? "bandera" : "tapada"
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
        let path = Path(rect)
        if c.isRevealed {
            if c.isMine {
                ctx.fill(path, with: .color(index == exploded ? Arcade.red : Color.black))
                drawSprite(Self.mineSprite, in: rect, color: index == exploded ? .white : Arcade.red, ctx: ctx)
            } else {
                ctx.stroke(path, with: .color(Arcade.darkGray), lineWidth: 1)
                if c.count > 0 {
                    let text = Text("\(c.count)")
                        .font(Arcade.font(rect.height * 0.62))
                        .foregroundColor(Self.numberColor(c.count))
                    ctx.draw(text, at: CGPoint(x: rect.midX, y: rect.midY))
                }
            }
        } else {
            ctx.fill(path, with: .color(Arcade.blue))
            // Relieve de ficha: luz arriba y a la izquierda, sombra abajo y a la derecha.
            let edge = max(2, (rect.width * 0.12).rounded())
            ctx.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: edge, height: rect.height)), with: .color(.white.opacity(0.35)))
            ctx.fill(Path(CGRect(x: rect.maxX - edge, y: rect.minY, width: edge, height: rect.height)), with: .color(Arcade.darkBlue))
            ctx.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: edge)), with: .color(.white.opacity(0.6)))
            ctx.fill(Path(CGRect(x: rect.minX, y: rect.maxY - edge, width: rect.width, height: edge)), with: .color(Arcade.darkBlue))
            if c.isFlagged {
                drawSprite(Self.flagSprite, in: rect, color: Arcade.yellow, ctx: ctx)
            }
        }
    }

    private func drawSprite(_ rows: [String], in rect: CGRect, color: Color, ctx: GraphicsContext) {
        let px = rect.width / CGFloat(rows.count + 3)
        var path = Path()
        for (y, row) in rows.enumerated() {
            for (x, c) in row.enumerated() where c == "#" {
                path.addRect(CGRect(x: rect.minX + (CGFloat(x) + 1.5) * px, y: rect.minY + (CGFloat(y) + 1.5) * px, width: px + 0.3, height: px + 0.3))
            }
        }
        ctx.fill(path, with: .color(color))
    }

    private static let mineSprite = ["....#....", ".#.###.#.", "..#####..", ".##.####.", "#########", ".#######.", "..#####..", ".#.###.#.", "....#...."]
    private static let flagSprite = ["..##.....", "..####...", "..######.", "..######.", "..####...", "..##.....", "..#......", "..#......", ".####...."]

    static func numberColor(_ n: Int) -> Color {
        switch n {
        case 1: Arcade.cyan
        case 2: Arcade.green
        case 3: Arcade.red
        case 4: Arcade.magenta
        case 5: Arcade.orange
        case 6: Arcade.cyan
        case 7: Color.white
        default: Arcade.gray
        }
    }
}
