import SwiftUI

extension PuzzleLevel {
    /// (filas, columnas) en vertical; en horizontal se giran.
    var memoryShape: (rows: Int, cols: Int) {
        switch self {
        case .easy: (4, 3)
        case .medium: (4, 4)
        case .hard: (6, 5)
        }
    }

    var memoryPairs: Int { memoryShape.rows * memoryShape.cols / 2 }
}

/// Dibujos de las cartas: SF Symbol + color.
enum MemoryMatchFaces {
    static let all: [(symbol: String, color: Color, name: String)] = [
        ("star.fill", Arcade.yellow, "estrella"),
        ("heart.fill", Arcade.red, "corazón"),
        ("bolt.fill", Arcade.yellow, "rayo"),
        ("leaf.fill", Arcade.green, "hoja"),
        ("moon.fill", Arcade.magenta, "luna"),
        ("flame.fill", Arcade.orange, "fuego"),
        ("drop.fill", Arcade.cyan, "gota"),
        ("crown.fill", Arcade.orange, "corona"),
        ("gamecontroller.fill", Arcade.blue, "control"),
        ("pawprint.fill", Arcade.orange, "huella"),
        ("music.note", Arcade.magenta, "nota musical"),
        ("airplane", Arcade.cyan, "avión"),
        ("snowflake", Arcade.cyan, "copo de nieve"),
        ("sun.max.fill", Arcade.yellow, "sol"),
        ("fish.fill", Arcade.cyan, "pez"),
        ("tortoise.fill", Arcade.green, "tortuga"),
        ("cloud.rain.fill", Arcade.gray, "nube"),
        ("balloon.fill", Arcade.red, "globo"),
    ]
}

@MainActor
@Observable
final class MemoryMatchGame {
    let session: GameSession
    private(set) var level: PuzzleLevel?
    private(set) var board = MemoryMatchBoard(pairs: 6)
    private(set) var startDate: Date?
    private(set) var endDate: Date?
    private(set) var isOver = false
    /// Último par encontrado (para el destello).
    private(set) var lastMatch: Int?
    /// Columnas fijas desde la primera carta: al girar o doblar el teléfono nada cambia de lugar.
    private(set) var columns: Int?

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()
    @ObservationIgnored private var streak = 0

    init(session: GameSession) {
        self.session = session
    }

    func choose(_ level: PuzzleLevel) {
        self.level = level
        columns = nil
        let faces = Array(MemoryMatchFaces.all.indices.shuffled().prefix(level.memoryPairs))
        board = MemoryMatchBoard(pairs: level.memoryPairs, faces: faces)
    }

    func elapsed(at now: Date) -> Int {
        guard let startDate else { return 0 }
        return Int(session.activeTime(from: startDate, to: endDate ?? now))
    }

    func tap(_ i: Int, columns shown: Int) {
        guard !isOver else { return }
        if columns == nil { columns = shown }
        if board.needsResolve {
            // Tocar rápido tapa el fallo anterior sin esperar.
            board.resolveMiss()
        }
        if startDate == nil { startDate = .now }
        switch board.flip(i) {
        case .ignored:
            return
        case .first:
            Haptics.tap()
            Sonido.play(.voltear)
        case .match:
            Haptics.hit()
            lastMatch = board.cards[i].face
            // Las parejas seguidas suben de tono.
            Sonido.play(.par, notas: min(12, streak * 2))
            streak += 1
            let color = MemoryMatchFaces.all[board.cards[i].face % MemoryMatchFaces.all.count].color
            let cols = columns ?? shown
            for k in board.cards.indices where board.cards[k].face == board.cards[i].face {
                fx.lanza(casilla: k, columnas: cols, filas: board.cards.count / max(1, cols), color: color, cantidad: 24, alcance: 0.16)
            }
            if board.isComplete { win() }
        case .miss:
            Haptics.selection()
            Sonido.play(.voltear)
            Sonido.play(.error, volumen: 0.5)
            streak = 0
            let movesAtMiss = board.moves
            Task {
                guard await session.wait(.milliseconds(850)) else { return }
                if board.needsResolve, board.moves == movesAtMiss { board.resolveMiss() }
            }
        }
    }

    private func win() {
        isOver = true
        endDate = .now
        Haptics.success()
        Sonido.play(.nivel)
        Impacto.golpe(.medio, color: Arcade.magenta)
        let pairs = board.pairs
        let extraMoves = max(0, board.moves - pairs)
        let base = pairs * 100
        let score = max(pairs * 10, base + board.bestStreak * 25 - extraMoves * 12 - elapsed(at: .now))
        Task {
            guard await session.wait(.milliseconds(1400)) else { return }
            session.finishSolo(score: score, level: level?.rawValue)
        }
    }
}

struct MemoryMatchView: View {
    let session: GameSession
    @State private var game: MemoryMatchGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: MemoryMatchGame(session: session))
    }

    var body: some View {
        if game.level == nil {
            PuzzleLevelPicker(definition: session.definition, details: { "\($0.memoryPairs) parejas" }) { level in
                withAnimation(.linear(duration: 0.14)) { game.choose(level) }
            }
        } else {
            FoldAwareSplit {
                MemoryMatchGrid(game: game)
                    .padding(14)
            } secondary: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    PuzzleHUD(
                        session: session,
                        stats: [
                            ("Parejas", "\(game.board.matchedPairs)/\(game.board.pairs)"),
                            ("Intentos", "\(game.board.moves)"),
                            ("Tiempo", puzzleClock(game.elapsed(at: context.date))),
                        ],
                        message: game.isOver ? "¡Todas las parejas!" : "Encuentra las parejas con menos intentos",
                        level: game.level
                    ) {
                        EmptyView()
                    }
                }
            }
            .transition(.opacity)
        }
    }
}

struct MemoryMatchGrid: View {
    let game: MemoryMatchGame

    var body: some View {
        GeometryReader { proxy in
            let shape = (game.level ?? .easy).memoryShape
            let landscape = proxy.size.width > proxy.size.height
            let cols = game.columns ?? (landscape ? max(shape.rows, shape.cols) : min(shape.rows, shape.cols))
            let rows = shape.rows * shape.cols / cols
            let gap: CGFloat = 10
            let cardW = min(
                (proxy.size.width - gap * CGFloat(cols - 1)) / CGFloat(cols),
                ((proxy.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)) / 1.25
            )
            let cardH = cardW * 1.25
            let totalW = cardW * CGFloat(cols) + gap * CGFloat(cols - 1)
            let totalH = cardH * CGFloat(rows) + gap * CGFloat(rows - 1)

            ZStack(alignment: .topLeading) {
                ForEach(Array(game.board.cards.enumerated()), id: \.element.id) { i, card in
                    MemoryMatchCardView(card: card, width: cardW, celebrate: card.isMatched && game.lastMatch == card.face)
                        .frame(width: cardW, height: cardH)
                        .offset(x: CGFloat(i % cols) * (cardW + gap), y: CGFloat(i / cols) * (cardH + gap))
                        .onTapGesture { game.tap(i, columns: cols) }
                }
                if game.isOver {
                    PuzzleBanner(
                        text: game.board.moves == game.board.pairs ? "¡Memoria perfecta!" : "¡Completo!",
                        symbol: "star.fill", tint: Arcade.magenta
                    )
                        .frame(width: totalW, height: totalH)
                }
            }
            .frame(width: totalW, height: totalH, alignment: .topLeading)
            .estallidos(game.fx)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.linear(duration: 0.14), value: game.isOver)
        }
    }
}

struct MemoryMatchCardView: View {
    let card: MemoryMatchCard
    let width: CGFloat
    var celebrate = false

    var body: some View {
        let face = MemoryMatchFaces.all[card.face % MemoryMatchFaces.all.count]
        ZStack {
            // Frente
            Rectangle()
                .fill(.black)
                .overlay(
                    Rectangle()
                        .strokeBorder(card.isMatched ? face.color : .white, lineWidth: 4)
                )
                .overlay(
                    ArcadeSymbol(systemName: face.symbol)
                        .font(.system(size: width * 0.46, weight: .bold))
                        .foregroundStyle(face.color)
                )
                .opacity(card.isFaceUp ? 1 : 0)
            // Reverso
            Rectangle()
                .fill(Arcade.darkBlue)
                .overlay(
                    ArcadeSymbol(systemName: "questionmark")
                        .font(Arcade.font(width * 0.36))
                        .foregroundStyle(Arcade.yellow)
                )
                .overlay(
                    Rectangle()
                        .strokeBorder(Arcade.cyan, lineWidth: 4)
                )
                .opacity(card.isFaceUp ? 0 : 1)
        }
        .rotation3DEffect(.degrees(card.isFaceUp ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        // Contra-giro del contenido para que el frente no se vea al revés.
        .scaleEffect(x: card.isFaceUp ? -1 : 1)
        .scaleEffect(celebrate ? 1.06 : 1)
        .animation(.linear(duration: 0.14), value: card.isFaceUp)
        .animation(.linear(duration: 0.14), value: celebrate)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.isFaceUp || card.isMatched ? "Carta \(face.name)" : "Carta tapada")
        .accessibilityAddTraits(.isButton)
    }
}
