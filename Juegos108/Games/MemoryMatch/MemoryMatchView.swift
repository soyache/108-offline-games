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
    static let all: [(symbol: String, color: Color)] = [
        ("star.fill", Color(hex: 0xFFC733)),
        ("heart.fill", Color(hex: 0xFF5D73)),
        ("bolt.fill", Color(hex: 0xFFE14D)),
        ("leaf.fill", Color(hex: 0x3DDC97)),
        ("moon.fill", Color(hex: 0xB07CFF)),
        ("flame.fill", Color(hex: 0xFF8A3D)),
        ("drop.fill", Color(hex: 0x52C7FF)),
        ("crown.fill", Color(hex: 0xFFB000)),
        ("gamecontroller.fill", Color(hex: 0x7A8CFF)),
        ("pawprint.fill", Color(hex: 0xE0A070)),
        ("music.note", Color(hex: 0xFF7AD9)),
        ("airplane", Color(hex: 0x4DE3E3)),
        ("snowflake", Color(hex: 0xBFE9FF)),
        ("sun.max.fill", Color(hex: 0xFFD84D)),
        ("fish.fill", Color(hex: 0x5AB0FF)),
        ("tortoise.fill", Color(hex: 0x7CE0B8)),
        ("cloud.rain.fill", Color(hex: 0x9AA8FF)),
        ("balloon.fill", Color(hex: 0xFF6B7A)),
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

    init(session: GameSession) {
        self.session = session
    }

    func choose(_ level: PuzzleLevel) {
        self.level = level
        let faces = Array(MemoryMatchFaces.all.indices.shuffled().prefix(level.memoryPairs))
        board = MemoryMatchBoard(pairs: level.memoryPairs, faces: faces)
    }

    func elapsed(at now: Date) -> Int {
        guard let startDate else { return 0 }
        return Int((endDate ?? now).timeIntervalSince(startDate))
    }

    func tap(_ i: Int) {
        guard !isOver else { return }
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
        case .match:
            Haptics.hit()
            lastMatch = board.cards[i].face
            if board.isComplete { win() }
        case .miss:
            Haptics.selection()
            let movesAtMiss = board.moves
            Task {
                try? await Task.sleep(for: .milliseconds(850))
                if board.needsResolve, board.moves == movesAtMiss { board.resolveMiss() }
            }
        }
    }

    private func win() {
        isOver = true
        endDate = .now
        Haptics.success()
        let pairs = board.pairs
        let extraMoves = max(0, board.moves - pairs)
        let base = pairs * 100
        let score = max(pairs * 10, base + board.bestStreak * 25 - extraMoves * 12 - elapsed(at: .now))
        Task {
            try? await Task.sleep(for: .milliseconds(1400))
            session.finishSolo(score: score)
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
                withAnimation(.spring(duration: 0.35)) { game.choose(level) }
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
                        message: game.isOver ? "¡Todas las parejas!" : "Encuentra las parejas con menos intentos"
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
            let rows = landscape ? min(shape.rows, shape.cols) : max(shape.rows, shape.cols)
            let cols = landscape ? max(shape.rows, shape.cols) : min(shape.rows, shape.cols)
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
                        .onTapGesture { game.tap(i) }
                }
                if game.isOver {
                    PuzzleBanner(text: "¡Memoria perfecta!", symbol: "brain.head.profile", tint: Color(hex: 0xFF7AD9))
                        .frame(width: totalW, height: totalH)
                }
            }
            .frame(width: totalW, height: totalH, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(duration: 0.35), value: game.isOver)
        }
    }
}

struct MemoryMatchCardView: View {
    let card: MemoryMatchCard
    let width: CGFloat
    var celebrate = false

    var body: some View {
        let face = MemoryMatchFaces.all[card.face % MemoryMatchFaces.all.count]
        let radius = width * 0.16
        ZStack {
            // Frente
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.white.opacity(card.isMatched ? 0.1 : 0.16))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(face.color.opacity(card.isMatched ? 0.9 : 0.5), lineWidth: 2)
                )
                .overlay(
                    Image(systemName: face.symbol)
                        .font(.system(size: width * 0.46, weight: .bold))
                        .foregroundStyle(face.color)
                        .shadow(color: face.color.opacity(0.7), radius: card.isMatched ? 10 : 0)
                )
                .opacity(card.isFaceUp ? 1 : 0)
            // Reverso
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFF7AD9), Color(hex: 0x7A3DFF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    Image(systemName: "questionmark")
                        .font(.system(size: width * 0.36, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(.white.opacity(0.3), lineWidth: 1)
                )
                .opacity(card.isFaceUp ? 0 : 1)
        }
        .rotation3DEffect(.degrees(card.isFaceUp ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        // Contra-giro del contenido para que el frente no se vea al revés.
        .scaleEffect(x: card.isFaceUp ? -1 : 1)
        .scaleEffect(celebrate ? 1.06 : 1)
        .animation(.spring(duration: 0.4), value: card.isFaceUp)
        .animation(.spring(duration: 0.3, bounce: 0.5), value: celebrate)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.isFaceUp || card.isMatched ? "Carta \(face.symbol)" : "Carta tapada")
        .accessibilityAddTraits(.isButton)
    }
}
