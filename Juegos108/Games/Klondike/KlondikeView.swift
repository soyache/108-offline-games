import SwiftUI

extension PuzzleLevel {
    var klondikeDraw: Int { self == .easy ? 1 : 3 }
    var klondikeUndo: Bool { self != .hard }

    var klondikeDetails: String {
        switch self {
        case .easy: "Robas 1 carta · deshacer libre"
        case .medium: "Robas 3 cartas · deshacer libre"
        case .hard: "Robas 3 cartas · sin deshacer"
        }
    }
}

@MainActor
@Observable
final class KlondikeGame {
    let session: GameSession
    private(set) var level: PuzzleLevel?
    private(set) var board = KlondikeBoard()
    private(set) var history: [KlondikeBoard] = []
    private(set) var startDate: Date?
    private(set) var endDate: Date?
    private(set) var isOver = false
    private(set) var won = false
    private(set) var isAutoCompleting = false
    /// Carta elegida para mover tocando después el destino.
    private(set) var selection: KlondikePile?
    /// Para la animación de "no se puede".
    private(set) var shakeID: Int?
    private(set) var shakeCount = 0

    var hasSelection: Bool { selection != nil }

    init(session: GameSession) {
        self.session = session
    }

    func choose(_ level: PuzzleLevel) {
        self.level = level
        board = KlondikeBoard(drawCount: level.klondikeDraw)
        startDate = .now
    }

    var canUndo: Bool { (level?.klondikeUndo ?? true) && !history.isEmpty && !isOver && !isAutoCompleting }

    func elapsed(at now: Date) -> Int {
        guard let startDate else { return 0 }
        return Int((endDate ?? now).timeIntervalSince(startDate))
    }

    private func apply(_ change: (inout KlondikeBoard) -> Bool) -> Bool {
        var next = board
        guard change(&next) else { return false }
        history.append(board)
        if history.count > 200 { history.removeFirst() }
        board = next
        return true
    }

    func tapStock() {
        guard !isOver, !isAutoCompleting else { return }
        selection = nil
        _ = apply { b in
            guard !(b.stock.isEmpty && b.waste.isEmpty) else { return false }
            b.draw()
            return true
        }
        Haptics.tap()
    }

    /// Tocar una carta: si hay una seleccionada, intenta moverla aquí; si no, jugada automática.
    func tap(_ pile: KlondikePile) {
        guard !isOver, !isAutoCompleting else { return }
        if let from = selection {
            selection = nil
            if tryMove(from, to: pile) { return }
        }
        guard !board.cards(at: pile).isEmpty else { return }
        if apply({ $0.autoMove(pile) }) {
            Haptics.hit()
            afterMove()
        } else {
            // No hay jugada obvia: queda seleccionada para elegir destino.
            selection = pile
            Haptics.selection()
        }
    }

    /// Tocar una fundación o columna vacía como destino.
    func tapTarget(_ pile: KlondikePile) {
        guard let from = selection else { return }
        selection = nil
        if !tryMove(from, to: pile) {
            Haptics.error()
            shakeID = cardID(at: from)
            shakeCount += 1
        }
    }

    private func tryMove(_ from: KlondikePile, to pile: KlondikePile) -> Bool {
        let ok: Bool
        switch pile {
        case .foundation(let f): ok = apply { $0.move(from, toFoundation: f) }
        case .tableau(let c, _): ok = apply { $0.move(from, toTableau: c) }
        default: ok = false
        }
        if ok {
            Haptics.hit()
            afterMove()
        }
        return ok
    }

    private func cardID(at pile: KlondikePile) -> Int? { board.cards(at: pile).first?.id }

    func undo() {
        guard canUndo, let last = history.popLast() else { return }
        board = last
        selection = nil
        Haptics.tap()
    }

    func isSelected(_ card: KlondikeCard) -> Bool {
        guard let selection else { return false }
        return board.cards(at: selection).contains { $0.id == card.id }
    }

    private func afterMove() {
        if board.isWon {
            win()
        } else if board.canAutoComplete {
            autoComplete()
        }
    }

    private func autoComplete() {
        isAutoCompleting = true
        Task {
            while !board.isWon {
                try? await Task.sleep(for: .milliseconds(110))
                guard board.autoCompleteStep() else { break }
                Haptics.tap()
            }
            isAutoCompleting = false
            if board.isWon { win() }
        }
    }

    private func win() {
        guard !isOver else { return }
        isOver = true
        won = true
        endDate = .now
        Haptics.success()
        let bonus = max(0, 2000 - elapsed(at: .now) * 2)
        let score = board.score + bonus
        Task {
            try? await Task.sleep(for: .milliseconds(1600))
            session.finishSolo(score: score)
        }
    }

    func finishNow() {
        guard !isOver else { return }
        isOver = true
        endDate = .now
        session.finishSolo(score: board.score)
    }
}

struct KlondikeView: View {
    let session: GameSession
    @State private var game: KlondikeGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: KlondikeGame(session: session))
    }

    var body: some View {
        if game.level == nil {
            PuzzleLevelPicker(definition: session.definition, details: { $0.klondikeDetails }) { level in
                withAnimation(.spring(duration: 0.35)) { game.choose(level) }
            }
        } else {
            FoldAwareSplit(secondaryFraction: 0.3) {
                KlondikeTableView(game: game)
                    .padding(10)
            } secondary: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    PuzzleHUD(
                        session: session,
                        stats: [
                            ("Puntos", "\(game.board.score)"),
                            ("Tiempo", puzzleClock(game.elapsed(at: context.date))),
                            ("Jugadas", "\(game.board.moves)"),
                        ]
                    ) {
                        if game.level?.klondikeUndo ?? true {
                            PuzzleActionButton(title: "Deshacer", symbol: "arrow.uturn.backward", isEnabled: game.canUndo) {
                                withAnimation(.spring(duration: 0.3)) { game.undo() }
                            }
                        }
                        PuzzleActionButton(title: "Terminar", symbol: "flag.checkered", isEnabled: !game.isOver) {
                            game.finishNow()
                        }
                    }
                }
            }
            .transition(.opacity)
        }
    }
}

/// La mesa: mazo, descarte, 4 fundaciones y 7 columnas. Todas las cartas viven en un
/// mismo `ZStack` con posición absoluta, así cualquier movimiento se anima solo.
struct KlondikeTableView: View {
    let game: KlondikeGame

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let gap = max(4, w * 0.012)
            let cardW = min((w - gap * 8) / 7, (h - gap * 3) / 4.2)
            let cardH = cardW * 1.4
            let left = (w - (cardW * 7 + gap * 6)) / 2
            let tableauTop = cardH + gap * 3
            let layout = KlondikeLayout(
                board: game.board, cardW: cardW, cardH: cardH, gap: gap, left: left,
                tableauTop: tableauTop, maxHeight: h
            )

            ZStack(alignment: .topLeading) {
                // Huecos vacíos.
                slot(symbol: game.board.stock.isEmpty ? "arrow.clockwise" : nil, frame: layout.stockFrame)
                    .onTapGesture { withAnimation(.spring(duration: 0.3)) { game.tapStock() } }
                slot(symbol: nil, frame: layout.wasteFrame)
                ForEach(0..<4, id: \.self) { f in
                    slot(symbol: nil, text: "A", frame: layout.foundationFrame(f))
                        .onTapGesture { withAnimation(.spring(duration: 0.3)) { game.tapTarget(.foundation(f)) } }
                }
                ForEach(0..<7, id: \.self) { c in
                    slot(symbol: nil, text: "K", frame: layout.columnFrame(c))
                        .onTapGesture { withAnimation(.spring(duration: 0.3)) { game.tapTarget(.tableau(c, 0)) } }
                }

                ForEach(layout.placed, id: \.card.id) { item in
                    KlondikeCardView(card: item.card, width: cardW, selected: game.isSelected(item.card))
                        .frame(width: cardW, height: cardH)
                        .position(x: item.frame.midX, y: item.frame.midY)
                        .zIndex(item.z)
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.32)) {
                                switch item.pile {
                                case .stock: game.tapStock()
                                case .foundation(let f):
                                    if game.hasSelection, !game.isSelected(item.card) { game.tapTarget(.foundation(f)) } else { game.tap(item.pile) }
                                default: game.tap(item.pile)
                                }
                            }
                        }
                        .keyframeAnimator(initialValue: 0.0, trigger: game.shakeCount) { [shakes = game.shakeID == item.card.id] view, x in
                            view.offset(x: shakes ? x : 0)
                        } keyframes: { _ in
                            KeyframeTrack {
                                CubicKeyframe(-8, duration: 0.06)
                                CubicKeyframe(8, duration: 0.08)
                                CubicKeyframe(-5, duration: 0.07)
                                CubicKeyframe(0, duration: 0.06)
                            }
                        }
                }

                if game.won {
                    PuzzleBanner(text: "¡Ganaste!", symbol: "suit.heart.fill", tint: Color(hex: 0xFF5D73))
                        .frame(width: w, height: h)
                        .zIndex(1000)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .animation(.spring(duration: 0.32), value: game.board.moves)
            .animation(.spring(duration: 0.3), value: game.won)
        }
    }

    private func slot(symbol: String?, text: String? = nil, frame: CGRect) -> some View {
        RoundedRectangle(cornerRadius: frame.width * 0.12, style: .continuous)
            .strokeBorder(.white.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: frame.width * 0.12, style: .continuous))
            .overlay {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: frame.width * 0.32, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                } else if let text {
                    Text(text)
                        .font(.system(size: frame.width * 0.36, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.18))
                }
            }
            .frame(width: frame.width, height: frame.height)
            .contentShape(Rectangle())
            .position(x: frame.midX, y: frame.midY)
    }
}

/// Calcula dónde va cada carta.
struct KlondikeLayout {
    struct Placed {
        let card: KlondikeCard
        let pile: KlondikePile
        let frame: CGRect
        let z: Double
    }

    let cardW: CGFloat
    let cardH: CGFloat
    let gap: CGFloat
    let left: CGFloat
    let tableauTop: CGFloat
    private(set) var placed: [Placed] = []

    init(board: KlondikeBoard, cardW: CGFloat, cardH: CGFloat, gap: CGFloat, left: CGFloat, tableauTop: CGFloat, maxHeight: CGFloat) {
        self.cardW = cardW
        self.cardH = cardH
        self.gap = gap
        self.left = left
        self.tableauTop = tableauTop

        for (i, card) in board.stock.enumerated() {
            placed.append(Placed(card: card, pile: .stock, frame: stockFrame, z: Double(i)))
        }
        // Descarte: con "robar 3" se ven abiertas las últimas 3.
        let fanCount = board.drawCount == 1 ? 1 : 3
        let visibleStart = max(0, board.waste.count - fanCount)
        for (i, card) in board.waste.enumerated() {
            var frame = wasteFrame
            if i >= visibleStart { frame.origin.x += CGFloat(i - visibleStart) * cardW * 0.28 }
            placed.append(Placed(card: card, pile: .waste, frame: frame, z: 100 + Double(i)))
        }
        for f in 0..<4 {
            for (i, card) in board.foundations[f].enumerated() {
                placed.append(Placed(card: card, pile: .foundation(f), frame: foundationFrame(f), z: 200 + Double(i)))
            }
        }
        let available = maxHeight - tableauTop - cardH
        for c in 0..<7 {
            let col = board.tableau[c]
            let downs = col.filter { !$0.faceUp }.count
            let ups = max(0, col.count - downs - 1)
            var downStep = cardH * 0.13
            var upStep = cardH * 0.3
            let needed = CGFloat(downs) * downStep + CGFloat(ups) * upStep
            if needed > available, needed > 0 {
                let k = max(0.25, available / needed)
                downStep *= k
                upStep *= k
            }
            var y = tableauTop
            for (i, card) in col.enumerated() {
                let frame = CGRect(x: columnX(c), y: y, width: cardW, height: cardH)
                placed.append(Placed(card: card, pile: .tableau(c, i), frame: frame, z: 300 + Double(i)))
                y += card.faceUp ? upStep : downStep
            }
        }
    }

    func columnX(_ c: Int) -> CGFloat { left + CGFloat(c) * (cardW + gap) }
    var stockFrame: CGRect { CGRect(x: columnX(0), y: gap, width: cardW, height: cardH) }
    var wasteFrame: CGRect { CGRect(x: columnX(1), y: gap, width: cardW, height: cardH) }
    func foundationFrame(_ f: Int) -> CGRect { CGRect(x: columnX(3 + f), y: gap, width: cardW, height: cardH) }
    func columnFrame(_ c: Int) -> CGRect { CGRect(x: columnX(c), y: tableauTop, width: cardW, height: cardH) }
}

/// Una carta de la baraja francesa, dibujada con SwiftUI.
struct KlondikeCardView: View {
    let card: KlondikeCard
    let width: CGFloat
    var selected = false

    var body: some View {
        let radius = width * 0.12
        ZStack {
            if card.faceUp {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [.white, Color(hex: 0xEEF0FA)], startPoint: .top, endPoint: .bottom))
                let ink = card.isRed ? Color(hex: 0xE23A55) : Color(hex: 0x1E2340)
                VStack(alignment: .leading, spacing: -width * 0.04) {
                    Text(card.rankText)
                        .font(.system(size: width * 0.34, weight: .heavy, design: .rounded))
                    Text(card.suitSymbol)
                        .font(.system(size: width * 0.26))
                }
                .foregroundStyle(ink)
                .padding(.leading, width * 0.08)
                .padding(.top, width * 0.04)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Text(card.suitSymbol)
                    .font(.system(size: width * 0.55))
                    .foregroundStyle(ink.opacity(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, width * 0.08)
                    .padding(.bottom, width * 0.02)
            } else {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x7A3DFF), Color(hex: 0x3B3FCF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: radius * 0.7, style: .continuous)
                    .strokeBorder(.white.opacity(0.35), lineWidth: max(1, width * 0.025))
                    .padding(width * 0.08)
                Image(systemName: "suit.diamond.fill")
                    .font(.system(size: width * 0.3))
                    .foregroundStyle(.white.opacity(0.3))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(selected ? Theme.accent : Color.black.opacity(0.18), lineWidth: selected ? 3 : 0.8)
        )
        .shadow(color: selected ? Theme.accent.opacity(0.7) : .black.opacity(0.3), radius: selected ? 8 : 2, y: 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.faceUp ? "\(card.rankText) de \(Self.suitName(card.suit))" : "Carta boca abajo")
    }

    static func suitName(_ suit: Int) -> String {
        ["picas", "corazones", "diamantes", "tréboles"][suit]
    }
}
