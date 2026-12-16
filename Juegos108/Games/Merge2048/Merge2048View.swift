import SwiftUI

@MainActor
@Observable
final class Merge2048Game {
    let session: GameSession
    private(set) var board = Merge2048Board()
    private(set) var moves = 0
    private(set) var history: [Merge2048Board] = []
    private(set) var isOver = false
    /// Ya se mostró el aviso de 2048 (se puede seguir jugando).
    private(set) var reached2048 = false
    var showWinBanner = false
    var undosLeft = 3

    init(session: GameSession) {
        self.session = session
        board.spawn()
        board.spawn()
    }

    func swipe(_ direction: Merge2048Direction) {
        guard !isOver else { return }
        let before = board
        guard board.slide(direction) else {
            Haptics.selection()
            return
        }
        history.append(before)
        if history.count > 20 { history.removeFirst() }
        moves += 1
        board.spawn()
        if board.tiles.contains(where: \.merged) { Haptics.hit() } else { Haptics.tap() }
        if !reached2048, board.maxTile >= 2048 {
            reached2048 = true
            showWinBanner = true
            Haptics.success()
            Task {
                guard await session.wait(.seconds(2)) else { return }
                showWinBanner = false
            }
        }
        if !board.canMove {
            isOver = true
            Haptics.error()
            Task {
                guard await session.wait(.milliseconds(1200)) else { return }
                session.finishSolo(score: board.score)
            }
        }
    }

    var canUndo: Bool { !isOver && undosLeft > 0 && !history.isEmpty }

    func undo() {
        guard canUndo, let last = history.popLast() else { return }
        board = last
        undosLeft -= 1
        moves = max(0, moves - 1)
    }

    func finishNow() {
        guard !isOver else { return }
        isOver = true
        session.finishSolo(score: board.score)
    }
}

struct Merge2048View: View {
    let session: GameSession
    @State private var game: Merge2048Game
    @State private var confirmEnd = false

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: Merge2048Game(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            Merge2048BoardView(game: game)
                .padding(16)
        } secondary: {
            PuzzleHUD(
                session: session,
                stats: [
                    ("Puntos", "\(game.board.score)"),
                    ("Mayor", "\(game.board.maxTile)"),
                    ("Jugadas", "\(game.moves)"),
                ],
                message: game.isOver ? "Ya no hay movimientos" : "Desliza para juntar fichas iguales"
            ) {
                PuzzleActionButton(title: "Deshacer (\(game.undosLeft))", symbol: "arrow.uturn.backward", isEnabled: game.canUndo) {
                    withAnimation(.linear(duration: 0.14)) { game.undo() }
                }
                PuzzleActionButton(title: "Terminar", symbol: "flag.checkered", isEnabled: !game.isOver) {
                    confirmEnd = true
                }
            }
        }
        .arcadeDialog(
            "¿Terminar la partida?", isPresented: $confirmEnd,
            message: "Se guarda tu puntaje de ahora.", confirm: "Terminar", cancel: "Seguir jugando"
        ) { game.finishNow() }
    }
}

struct Merge2048BoardView: View {
    let game: Merge2048Game

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let gap = side * 0.03
            let cell = (side - gap * 5) / 4
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(.black)
                    .overlay(Rectangle().strokeBorder(Arcade.orange, lineWidth: 4))
                ForEach(0..<16, id: \.self) { i in
                    Rectangle()
                        .strokeBorder(Arcade.darkGray, lineWidth: 2)
                        .frame(width: cell, height: cell)
                        .offset(x: gap + CGFloat(i % 4) * (cell + gap), y: gap + CGFloat(i / 4) * (cell + gap))
                }
                ForEach(game.board.tiles) { tile in
                    Merge2048TileView(tile: tile, size: cell)
                        .offset(x: gap + CGFloat(tile.col) * (cell + gap), y: gap + CGFloat(tile.row) * (cell + gap))
                        .zIndex(Double(tile.value))
                }
                if game.showWinBanner {
                    PuzzleBanner(text: "¡2048!", symbol: "crown.fill")
                        .frame(width: side, height: side)
                        .zIndex(100_000)
                }
            }
            .frame(width: side, height: side)
            .animation(.linear(duration: 0.14), value: game.board.tiles)
            .animation(.linear(duration: 0.14), value: game.showWinBanner)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 18)
                    .onEnded { value in
                        let dx = value.translation.width, dy = value.translation.height
                        guard max(abs(dx), abs(dy)) > 24 else { return }
                        if abs(dx) > abs(dy) {
                            game.swipe(dx > 0 ? .right : .left)
                        } else {
                            game.swipe(dy > 0 ? .down : .up)
                        }
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tablero de 2048. Puntos \(game.board.score). Ficha mayor \(game.board.maxTile).")
            .accessibilityAction(named: "Arriba") { game.swipe(.up) }
            .accessibilityAction(named: "Abajo") { game.swipe(.down) }
            .accessibilityAction(named: "Izquierda") { game.swipe(.left) }
            .accessibilityAction(named: "Derecha") { game.swipe(.right) }
        }
    }
}

struct Merge2048TileView: View {
    let tile: Merge2048Tile
    let size: CGFloat
    @State private var appeared = false
    @State private var pop = false

    var body: some View {
        let color = Self.color(for: tile.value)
        Text("\(tile.value)")
            .font(Arcade.font(size * Self.fontScale(tile.value)))
            .foregroundStyle(Self.darkText.contains(tile.value) ? .black : .white)
            .minimumScaleFactor(0.5)
            .frame(width: size, height: size)
            .background(color)
            .overlay(Rectangle().strokeBorder(.white.opacity(0.7), lineWidth: 3))
            .scaleEffect(appeared ? (pop ? 1.12 : 1) : 0.2)
            .onAppear {
                withAnimation(.linear(duration: 0.14).delay(tile.isNew ? 0.08 : 0)) { appeared = true }
            }
            .onChange(of: tile.value) {
                withAnimation(.linear(duration: 0.14)) { pop = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(120))
                    withAnimation(.linear(duration: 0.14)) { pop = false }
                }
            }
    }

    static func fontScale(_ value: Int) -> CGFloat {
        switch value {
        case ..<100: 0.42
        case ..<1000: 0.34
        default: 0.27
        }
    }

    static let darkText: Set<Int> = [2, 4, 8, 64, 256, 2048]

    static func color(for value: Int) -> Color {
        switch value {
        case 2: .white
        case 4: Arcade.cyan
        case 8: Arcade.yellow
        case 16: Arcade.blue
        case 32: Arcade.red
        case 64: Arcade.orange
        case 128: Arcade.darkGreen
        case 256: Arcade.green
        case 512: Arcade.darkRed
        case 1024: Arcade.darkBlue
        case 2048: Arcade.magenta
        default: .black
        }
    }
}
