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
                try? await Task.sleep(for: .seconds(2))
                showWinBanner = false
            }
        }
        if !board.canMove {
            isOver = true
            Haptics.error()
            Task {
                try? await Task.sleep(for: .milliseconds(1200))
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
                    withAnimation(.spring(duration: 0.25)) { game.undo() }
                }
                PuzzleActionButton(title: "Terminar", symbol: "flag.checkered", isEnabled: !game.isOver) {
                    game.finishNow()
                }
            }
        }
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
                RoundedRectangle(cornerRadius: side * 0.05, style: .continuous)
                    .fill(Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: side * 0.05, style: .continuous)
                            .strokeBorder(.white.opacity(0.12))
                    )
                ForEach(0..<16, id: \.self) { i in
                    RoundedRectangle(cornerRadius: cell * 0.16, style: .continuous)
                        .fill(Color.white.opacity(0.06))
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
            .animation(.spring(duration: 0.18), value: game.board.tiles)
            .animation(.spring(duration: 0.3), value: game.showWinBanner)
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
        let colors = Self.colors(for: tile.value)
        Text("\(tile.value)")
            .font(.system(size: size * Self.fontScale(tile.value), weight: .heavy, design: .rounded))
            .foregroundStyle(tile.value <= 4 ? Color(hex: 0x2B2350) : .white)
            .minimumScaleFactor(0.5)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1)
            )
            .shadow(color: colors[0].opacity(tile.value >= 128 ? 0.7 : 0.25), radius: tile.value >= 128 ? 12 : 4)
            .scaleEffect(appeared ? (pop ? 1.12 : 1) : 0.2)
            .onAppear {
                withAnimation(.spring(duration: 0.25).delay(tile.isNew ? 0.08 : 0)) { appeared = true }
            }
            .onChange(of: tile.value) {
                withAnimation(.spring(duration: 0.12)) { pop = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(120))
                    withAnimation(.spring(duration: 0.2)) { pop = false }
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

    static func colors(for value: Int) -> [Color] {
        switch value {
        case 2: [Color(hex: 0xF4F1FF), Color(hex: 0xDCD6F7)]
        case 4: [Color(hex: 0xFFF0C8), Color(hex: 0xFFE19A)]
        case 8: [Color(hex: 0xFFB45E), Color(hex: 0xFF8A3D)]
        case 16: [Color(hex: 0xFF8A5B), Color(hex: 0xFF5F3D)]
        case 32: [Color(hex: 0xFF6B7A), Color(hex: 0xF0435A)]
        case 64: [Color(hex: 0xF0435A), Color(hex: 0xC92A4B)]
        case 128: [Color(hex: 0x7CE0B8), Color(hex: 0x2DBE8C)]
        case 256: [Color(hex: 0x52C7FF), Color(hex: 0x2A8DFF)]
        case 512: [Color(hex: 0x7A8CFF), Color(hex: 0x5A4BFF)]
        case 1024: [Color(hex: 0xB07CFF), Color(hex: 0x8A3DFF)]
        case 2048: [Color(hex: 0xFFD84D), Color(hex: 0xFFB000)]
        default: [Color(hex: 0x2B2B3F), Color(hex: 0x111122)]
        }
    }
}
