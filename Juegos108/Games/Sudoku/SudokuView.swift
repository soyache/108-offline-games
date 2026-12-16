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

    var isReady: Bool { !grid.isEmpty }

    func isGiven(_ i: Int) -> Bool { puzzle.indices.contains(i) && puzzle[i] != 0 }

    func elapsed(at now: Date) -> Int {
        guard let startDate else { return 0 }
        return Int((endDate ?? now).timeIntervalSince(startDate))
    }

    /// Cuántas veces está bien puesto cada número (para apagar los que ya están completos).
    func placedCount(_ value: Int) -> Int {
        grid.indices.filter { grid[$0] == value && solution[$0] == value }.count
    }

    func select(_ i: Int) {
        selected = i
        Haptics.selection()
    }

    func input(_ value: Int) {
        guard !isOver, let i = selected, isReady, !isGiven(i) else { return }
        if notesMode {
            guard grid[i] == 0 else { return }
            notes[i] ^= 1 << value
            Haptics.tap()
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
            if grid == solution { win() }
        } else {
            wrong.insert(i)
            mistakes += 1
            Haptics.error()
            if mistakes >= Self.maxMistakes { lose() }
        }
    }

    func erase() {
        guard !isOver, let i = selected, isReady, !isGiven(i) else { return }
        grid[i] = 0
        notes[i] = 0
        wrong.remove(i)
        Haptics.tap()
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
        let level = level ?? .easy
        let penalty = elapsed(at: .now) * 2 + mistakes * 200 + hintsUsed * 150
        let score = max(100, level.sudokuBase - penalty)
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            session.finishSolo(score: score)
        }
    }

    private func lose() {
        isOver = true
        endDate = .now
        let correct = grid.indices.filter { !isGiven($0) && grid[$0] == solution[$0] }.count
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            session.finishSolo(score: correct * 5)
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
                withAnimation(.spring(duration: 0.35)) { game.choose(level) }
            }
        } else if !game.isReady {
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text("Preparando el tablero…")
                    .font(.headline)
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
                        message: game.isOver ? (game.won ? "¡Sudoku resuelto!" : "Demasiados errores") : nil
                    ) {
                        PuzzleActionButton(title: "Notas", symbol: "pencil", isOn: game.notesMode, tint: Color(hex: 0x52C7FF)) {
                            game.notesMode.toggle()
                        }
                        PuzzleActionButton(title: "Borrar", symbol: "delete.left") { game.erase() }
                        PuzzleActionButton(title: "Pista", symbol: "lightbulb.fill", tint: Theme.accent) { game.hint() }
                    }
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
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                ForEach(0..<81, id: \.self) { i in
                    cellView(i, size: cell)
                        .offset(x: CGFloat(i % 9) * cell, y: CGFloat(i / 9) * cell)
                }
                SudokuGridLines()
                    .stroke(.white.opacity(0.14), lineWidth: 1)
                SudokuGridLines(boxesOnly: true)
                    .stroke(.white.opacity(0.55), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 2.5))
            .overlay {
                if game.won { PuzzleBanner(text: "¡Resuelto!", symbol: "checkmark.seal.fill", tint: Color(hex: 0x3DDC97)) }
            }
            .animation(.spring(duration: 0.3), value: game.won)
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
        let background: Color = isSelected ? Color(hex: 0x5E6BFF).opacity(0.75)
            : sameValue ? Color(hex: 0x5E6BFF).opacity(0.38)
            : isPeer ? Color.white.opacity(0.07) : .clear

        ZStack {
            Rectangle().fill(background)
            if value != 0 {
                Text("\(value)")
                    .font(.system(size: size * 0.6, weight: game.isGiven(i) ? .heavy : .semibold, design: .rounded))
                    .foregroundStyle(
                        game.wrong.contains(i) ? Color(hex: 0xFF5D73)
                            : game.isGiven(i) ? Color.white : Color(hex: 0x8FD3FF)
                    )
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            } else if game.notes[i] != 0 {
                SudokuNotesView(mask: game.notes[i], size: size)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onTapGesture { game.select(i) }
        .animation(.spring(duration: 0.2), value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fila \(i / 9 + 1), columna \(i % 9 + 1): \(value == 0 ? "vacía" : "\(value)")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                        .font(.system(size: small * 0.72, weight: .bold, design: .rounded))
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
                .foregroundStyle(game.notesMode ? Color(hex: 0x52C7FF) : .white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(CardPressStyle())
        .disabled(done || game.isOver)
        .opacity(done ? 0.25 : 1)
        .accessibilityLabel(game.notesMode ? "Nota \(value)" : "Número \(value)")
    }
}
