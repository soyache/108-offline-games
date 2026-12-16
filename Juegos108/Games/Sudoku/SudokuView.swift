import SwiftUI

extension PuzzleLevel {
    var sudokuGivens: Int {
        switch self {
        case .easy: 40
        case .medium: 32
        case .hard: 26
        }
    }

    var sudokuBase: Int {
        switch self {
        case .easy: 1500
        case .medium: 3000
        case .hard: 5000
        }
    }
}

@MainActor
@Observable
final class SudokuGame {
    static let maxMistakes = 3

    let session: GameSession
    private(set) var level: PuzzleLevel?
    private(set) var isGenerating = false
    private(set) var puzzle: [Int] = []
    private(set) var solution: [Int] = []
    /// Lo que hay escrito en cada casilla (pistas + jugador).
    private(set) var grid: [Int] = []
    /// Notas (lápiz) por casilla: bits 1…9.
    private(set) var notes: [Int] = Array(repeating: 0, count: 81)
    private(set) var wrong: Set<Int> = []
    private(set) var mistakes = 0
    private(set) var startDate: Date?
    private(set) var endDate: Date?
    private(set) var isOver = false
    private(set) var won = false
    var selected: Int?
    var notesMode = false

    init(session: GameSession) {
        self.session = session
    }

    func choose(_ level: PuzzleLevel) {
        self.level = level
        isGenerating = true
        let givens = level.sudokuGivens
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                SudokuEngine.makePuzzle(givens: givens)
            }.value
            puzzle = result.puzzle
            solution = result.solution
            grid = result.puzzle
            isGenerating = false
            startDate = .now
            selected = result.puzzle.firstIndex(of: 0)
        }
    }

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()

    var isReady: Bool { !grid.isEmpty }

    func isGiven(_ i: Int) -> Bool { puzzle.indices.contains(i) && puzzle[i] != 0 }

    func elapsed(at now: Date) -> Int {
        guard let startDate else { return 0 }
        return Int(session.activeTime(from: startDate, to: endDate ?? now))
    }

    /// Cuántas veces está bien puesto cada número (para apagar los que ya están completos).
    func placedCount(_ value: Int) -> Int {
        grid.indices.filter { grid[$0] == value && solution[$0] == value }.count
    }

    func select(_ i: Int) {
        selected = i
        Haptics.selection()
        Sonido.play(.seleccion, volumen: 0.7)
    }

    func input(_ value: Int) {
        guard !isOver, let i = selected, isReady, !isGiven(i) else { return }
        if notesMode {
            guard grid[i] == 0 else { return }
            notes[i] ^= 1 << value
            Haptics.tap()
            Sonido.play(.trazo, notas: value)
            return
        }
        if grid[i] == value { return }
        grid[i] = value
        notes[i] = 0
        if value == solution[i] {
            wrong.remove(i)
            // Quita esa nota de las casillas vecinas.
            for p in SudokuEngine.peers[i] { notes[p] &= ~(1 << value) }
            Haptics.hit()
            let done = completedCells(with: i)
            if done.isEmpty {
                Sonido.play(.ficha, notas: value)
                fx.lanza(casilla: i, columnas: 9, filas: 9, color: Arcade.cyan, cantidad: 10, alcance: 0.08)
            } else {
                // Fila, columna, cuadro o número completo.
                Sonido.play(.caja)
                Impacto.golpe(.leve)
                for c in done { fx.lanza(casilla: c, columnas: 9, filas: 9, color: Arcade.green, cantidad: 7, alcance: 0.07) }
            }
            if grid == solution { win() }
        } else {
            wrong.insert(i)
            mistakes += 1
            Haptics.error()
            Sonido.play(.error)
            Impacto.golpe(.medio, color: Arcade.red)
            fx.lanza(casilla: i, columnas: 9, filas: 9, color: Arcade.red, cantidad: 14, alcance: 0.1)
            if mistakes >= Self.maxMistakes { lose() }
        }
    }

    /// Casillas de los grupos (fila, columna, cuadro o número) que se completan al acertar la casilla `i`.
    func completedCells(with i: Int) -> Set<Int> {
        let r = i / 9, c = i % 9
        let groups = [
            (0..<81).filter { $0 / 9 == r }, (0..<81).filter { $0 % 9 == c },
            (0..<81).filter { $0 / 27 == r / 3 && $0 % 9 / 3 == c / 3 }, (0..<81).filter { solution[$0] == solution[i] },
        ]
        return groups.filter { $0.allSatisfy { grid[$0] == solution[$0] } }.reduce(into: []) { $0.formUnion($1) }
    }

    func erase() {
        guard !isOver, let i = selected, isReady, !isGiven(i) else { return }
        grid[i] = 0
        notes[i] = 0
        wrong.remove(i)
        Haptics.tap()
        Sonido.play(.carta)
    }

    /// Pista: escribe la respuesta correcta en la casilla elegida (cuenta como un error en la puntuación).
    var hintsUsed = 0
    func hint() {
        guard !isOver, isReady else { return }
        let target = selected.flatMap { (!isGiven($0) && grid[$0] != solution[$0]) ? $0 : nil }
            ?? grid.indices.first(where: { grid[$0] != solution[$0] })
        guard let i = target else { return }
        selected = i
        hintsUsed += 1
        let wasNotes = notesMode
        notesMode = false
        input(solution[i])
        notesMode = wasNotes
    }

    private func win() {
        isOver = true
        won = true
        endDate = .now
        selected = nil
        Haptics.success()
        Sonido.play(.nivel)
        Impacto.golpe(.medio, color: Arcade.green)
        let level = level ?? .easy
        let penalty = elapsed(at: .now) * 2 + mistakes * 200 + hintsUsed * 150
        let score = max(100, level.sudokuBase - penalty)
        Task {
            guard await session.wait(.milliseconds(1500)) else { return }
            session.finishSolo(score: score, level: level.rawValue)
        }
    }

    private func lose() {
        isOver = true
        Sonido.play(.derrota)
        endDate = .now
        let correct = grid.indices.filter { !isGiven($0) && grid[$0] == solution[$0] }.count
        Task {
            guard await session.wait(.milliseconds(1500)) else { return }
            session.finishSolo(score: correct * 5, level: level?.rawValue)
        }
    }
}

struct SudokuView: View {
    let session: GameSession
    @State private var game: SudokuGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: SudokuGame(session: session))
    }

    var body: some View {
        if game.level == nil {
            PuzzleLevelPicker(definition: session.definition, details: { "\($0.sudokuGivens) pistas · 3 errores máximo" }) { level in
                withAnimation(.linear(duration: 0.14)) { game.choose(level) }
            }
        } else if !game.isReady {
            VStack(spacing: 14) {
                ArcadeThinking(color: Arcade.yellow)
                Text("Preparando el tablero…")
                    .font(Arcade.font(17))
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            FoldAwareSplit {
                SudokuPlayArea(game: game)
                    .padding(12)
            } secondary: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    PuzzleHUD(
                        session: session,
                        stats: [
                            ("Tiempo", puzzleClock(game.elapsed(at: context.date))),
                            ("Errores", "\(game.mistakes)/\(SudokuGame.maxMistakes)"),
                            ("Nivel", game.level?.title ?? ""),
                        ],
                        message: game.isOver ? (game.won ? "¡Sudoku resuelto!" : "Demasiados errores") : nil,
                        level: game.level,
                        actions: [
                            AccionBarra(titulo: "Notas", simbolo: "pencil", color: Arcade.cyan, encendido: game.notesMode) {
                                game.notesMode.toggle()
                            },
                            AccionBarra(titulo: "Borrar", simbolo: "delete.left") { game.erase() },
                            AccionBarra(titulo: "Pista", simbolo: "lightbulb.fill", color: Theme.accent) { game.hint() },
                        ]
                    )
                }
            }
            .transition(.opacity)
        }
    }
}

/// Tablero + teclado numérico; se acomodan lado a lado si el espacio es ancho.
struct SudokuPlayArea: View {
    let game: SudokuGame

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height * 1.25
            if wide {
                let padWidth = min(proxy.size.width * 0.3, 220)
                HStack(spacing: 14) {
                    SudokuBoardView(game: game)
                    SudokuPad(game: game, columns: 3)
                        .frame(width: padWidth, height: padWidth)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let padHeight = min(proxy.size.width / 9 * 1.3, 64)
                VStack(spacing: 12) {
                    SudokuBoardView(game: game)
                    SudokuPad(game: game, columns: 9)
                        .frame(height: padHeight)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct SudokuBoardView: View {
    let game: SudokuGame

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let cell = side / 9
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(.black)
                ForEach(0..<81, id: \.self) { i in
                    cellView(i, size: cell)
                        .offset(x: CGFloat(i % 9) * cell, y: CGFloat(i / 9) * cell)
                }
                SudokuGridLines()
                    .stroke(Arcade.darkGray, lineWidth: 1)
                SudokuGridLines(boxesOnly: true)
                    .stroke(Arcade.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .square))
            }
            .frame(width: side, height: side)
            .clipShape(Rectangle())
            .overlay(Rectangle().strokeBorder(Arcade.cyan, lineWidth: 3))
            .estallidos(game.fx)
            .overlay {
                if game.won { PuzzleBanner(text: "¡Resuelto!", symbol: "checkmark.seal.fill", tint: Arcade.green) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func cellView(_ i: Int, size: CGFloat) -> some View {
        let value = game.grid[i]
        let sel = game.selected
        let selectedValue = sel.map { game.grid[$0] } ?? 0
        let isSelected = sel == i
        let isPeer = sel.map { SudokuEngine.peers[$0].contains(i) } ?? false
        let sameValue = value != 0 && value == selectedValue
        let background: Color = isSelected ? Arcade.blue
            : sameValue ? Arcade.darkBlue
            : isPeer ? Color(hex: 0x14172E) : .clear

        ZStack {
            Rectangle().fill(background)
            if value != 0 {
                Text("\(value)")
                    .font(Arcade.font(size * 0.6))
                    .foregroundStyle(
                        game.wrong.contains(i) ? Arcade.red
                            : game.isGiven(i) ? Color.white : Arcade.cyan
                    )
                    .transition(.identity)
            } else if game.notes[i] != 0 {
                SudokuNotesView(mask: game.notes[i], size: size)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onTapGesture { game.select(i) }
        .animation(.linear(duration: 0.14), value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fila \(i / 9 + 1), columna \(i % 9 + 1): \(value == 0 ? "vacía" : "\(value)")")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

struct SudokuNotesView: View {
    let mask: Int
    let size: CGFloat

    var body: some View {
        let small = size / 3
        ZStack(alignment: .topLeading) {
            ForEach(1...9, id: \.self) { v in
                if mask & (1 << v) != 0 {
                    Text("\(v)")
                        .font(Arcade.font(small * 0.72))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: small, height: small)
                        .offset(x: CGFloat((v - 1) % 3) * small, y: CGFloat((v - 1) / 3) * small)
                }
            }
        }
        .frame(width: size, height: size, alignment: .topLeading)
    }
}

struct SudokuGridLines: Shape {
    var boxesOnly = false

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step = rect.width / 9
        for k in 1..<9 where !boxesOnly || k % 3 == 0 {
            let x = rect.minX + CGFloat(k) * step
            p.move(to: CGPoint(x: x, y: rect.minY)); p.addLine(to: CGPoint(x: x, y: rect.maxY))
            let y = rect.minY + CGFloat(k) * rect.height / 9
            p.move(to: CGPoint(x: rect.minX, y: y)); p.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return p
    }
}

struct SudokuPad: View {
    let game: SudokuGame
    let columns: Int

    var body: some View {
        let rows = 9 / columns
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<rows, id: \.self) { r in
                GridRow {
                    ForEach(0..<columns, id: \.self) { c in
                        key(r * columns + c + 1)
                    }
                }
            }
        }
    }

    private func key(_ value: Int) -> some View {
        let done = game.placedCount(value) >= 9
        return Button {
            game.input(value)
        } label: {
            Text("\(value)")
                .font(Theme.titleFont(26))
                .minimumScaleFactor(0.5)
                .foregroundStyle(game.notesMode ? Arcade.cyan : .white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .arcadeFrame(game.notesMode ? Arcade.cyan : Arcade.blue)
        }
        .buttonStyle(CardPressStyle())
        .disabled(done || game.isOver)
        .opacity(done ? 0.25 : 1)
        .accessibilityLabel(game.notesMode ? "Nota \(value)" : "Número \(value)")
    }
}
