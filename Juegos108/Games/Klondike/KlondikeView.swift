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

    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()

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
        return Int(session.activeTime(from: startDate, to: endDate ?? now))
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
        Sonido.play(.carta)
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
            Sonido.play(.carta, notas: 3)
            afterMove()
        } else {
            // No hay jugada obvia: queda seleccionada para elegir destino.
            selection = pile
            Haptics.selection()
            Sonido.play(.seleccion)
        }
    }

    /// Tocar una fundación o columna vacía como destino.
    func tapTarget(_ pile: KlondikePile) {
        guard let from = selection else { return }
        selection = nil
        if !tryMove(from, to: pile) {
            Haptics.error()
            Sonido.play(.error)
            shakeID = cardID(at: from)
            shakeCount += 1
        }
    }

    /// Cartas que se levantan al arrastrar desde aquí (vacío si no se puede).
    func liftable(_ pile: KlondikePile) -> [KlondikeCard] {
        guard !isOver, !isAutoCompleting, pile != .stock else { return [] }
        return board.cards(at: pile)
    }

    /// Soltar las cartas arrastradas: prueba los destinos del más cercano al más lejano.
    func drop(_ from: KlondikePile, on targets: [KlondikePile]) {
        selection = nil
        guard !isOver, !isAutoCompleting else { return }
        for pile in targets where tryMove(from, to: pile) { return }
        Haptics.error()
        Sonido.play(.error)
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
            Sonido.play(.carta, notas: 3)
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
                guard await session.wait(.milliseconds(110)) else { return }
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
        Sonido.play(.nivel)
        Impacto.golpe(.medio, color: Arcade.red)
        let bonus = max(0, 2000 - elapsed(at: .now) * 2)
        let score = board.score + bonus
        Task {
            guard await session.wait(.milliseconds(1600)) else { return }
            session.finishSolo(score: score, level: level?.rawValue)
        }
    }

    func finishNow() {
        guard !isOver else { return }
        isOver = true
        endDate = .now
        session.finishSolo(score: board.score, level: level?.rawValue)
    }
}

struct KlondikeView: View {
    let session: GameSession
    @State private var game: KlondikeGame
    @State private var confirmEnd = false

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: KlondikeGame(session: session))
    }

    var body: some View {
        if game.level == nil {
            PuzzleLevelPicker(definition: session.definition, details: { $0.klondikeDetails }) { level in
                withAnimation(.linear(duration: 0.14)) { game.choose(level) }
            }
        } else {
            FoldAwareSplit(secondaryFraction: 0.25, stackedFraction: 0.34) {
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
                        ],
                        level: game.level
                    ) {
                        if game.level?.klondikeUndo ?? true {
                            PuzzleActionButton(title: "Deshacer", symbol: "arrow.uturn.backward", isEnabled: game.canUndo) {
                                withAnimation(.linear(duration: 0.14)) { game.undo() }
                            }
                        }
                        PuzzleActionButton(title: "Terminar", symbol: "flag.checkered", isEnabled: !game.isOver) {
                            confirmEnd = true
                        }
                    }
                }
            }
            .transition(.opacity)
            .arcadeDialog(
                "¿Terminar la partida?", isPresented: $confirmEnd,
                message: "Se guarda tu puntaje de ahora.", confirm: "Terminar", cancel: "Seguir jugando"
            ) { game.finishNow() }
        }
    }
}

/// La mesa: mazo, descarte, 4 fundaciones y 7 columnas. Todas las cartas viven en un
/// mismo `ZStack` con posición absoluta, así cualquier movimiento se anima solo.
struct KlondikeTableView: View {
    let game: KlondikeGame
    /// Cartas en el dedo y cuánto se han movido.
    @State private var lifted: Set<Int> = []
    @GestureState private var dragOffset: CGSize?

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let gap = max(4, w * 0.012)
            let cardW = min((w - gap * 8) / 7, (h - gap * 3) / 4.2)
            // Si sobra alto (pantalla ancha), cartas más altas.
            let cardH = min(cardW * 1.6, max(cardW * 1.4, (h - gap * 3) / 4.6))
            let left = (w - (cardW * 7 + gap * 6)) / 2
            let tableauTop = cardH + gap * 3
            let layout = KlondikeLayout(
                board: game.board, cardW: cardW, cardH: cardH, gap: gap, left: left,
                tableauTop: tableauTop, maxHeight: h
            )

            ZStack(alignment: .topLeading) {
                // Huecos vacíos.
                slot(symbol: game.board.stock.isEmpty ? "arrow.clockwise" : nil, frame: layout.stockFrame)
                    .onTapGesture { withAnimation(.linear(duration: 0.14)) { game.tapStock() } }
                slot(symbol: nil, frame: layout.wasteFrame)
                ForEach(0..<4, id: \.self) { f in
                    slot(symbol: nil, text: "A", frame: layout.foundationFrame(f))
                        .onTapGesture { withAnimation(.linear(duration: 0.14)) { game.tapTarget(.foundation(f)) } }
                }
                ForEach(0..<7, id: \.self) { c in
                    slot(symbol: nil, text: "K", frame: layout.columnFrame(c))
                        .onTapGesture { withAnimation(.linear(duration: 0.14)) { game.tapTarget(.tableau(c, 0)) } }
                }

                ForEach(layout.placed, id: \.card.id) { item in
                    KlondikeCardView(card: item.card, width: cardW, selected: game.isSelected(item.card))
                        .frame(width: cardW, height: cardH)
                        .position(x: item.frame.midX, y: item.frame.midY)
                        .offset(lifted.contains(item.card.id) ? dragOffset ?? .zero : .zero)
                        .zIndex(lifted.contains(item.card.id) && dragOffset != nil ? 500 + item.z : item.z)
                        .gesture(drag(item, layout: layout))
                        .onTapGesture {
                            withAnimation(.linear(duration: 0.14)) {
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
                    PuzzleBanner(text: "¡Ganaste!", symbol: "suit.heart.fill", tint: Arcade.red)
                        .frame(width: w, height: h)
                        .zIndex(1000)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .estallidos(game.fx)
            .onChange(of: game.board.foundations.map(\.count)) { before, now in
                // Carta a la fundación: sube la escala con el valor de la carta.
                for f in now.indices where now[f] > before[f] {
                    let frame = layout.foundationFrame(f)
                    Sonido.play(.par, notas: now[f] - 6, volumen: 0.8)
                    game.fx.lanza(en: UnitPoint(x: frame.midX / w, y: frame.midY / h), color: Arcade.yellow, cantidad: now[f] == 13 ? 40 : 14, alcance: now[f] == 13 ? 0.26 : 0.14)
                }
            }
            .animation(.linear(duration: 0.14), value: game.board.moves)
            .animation(.linear(duration: 0.14), value: game.won)
        }
    }

    private func drag(_ item: KlondikeLayout.Placed, layout: KlondikeLayout) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($dragOffset) { value, state, _ in state = value.translation }
            .onChanged { value in
                let first = abs(value.translation.width) + abs(value.translation.height) < 40
                if lifted.isEmpty || (first && !lifted.contains(item.card.id)) {
                    lifted = Set(game.liftable(item.pile).map(\.id))
                    if !lifted.isEmpty {
                        Haptics.selection()
                        Sonido.play(.carta, notas: 7, volumen: 0.5)
                    }
                }
            }
            .onEnded { value in
                defer { lifted = [] }
                guard !lifted.isEmpty else { return }
                let moved = item.frame.offsetBy(dx: value.translation.width, dy: value.translation.height)
                let targets = layout.targets(near: moved)
                guard !targets.isEmpty else { return }
                withAnimation(.linear(duration: 0.14)) { game.drop(item.pile, on: targets) }
            }
    }

    private func slot(symbol: String?, text: String? = nil, frame: CGRect) -> some View {
        Rectangle()
            .strokeBorder(Arcade.green, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            .background(Arcade.darkGreen.opacity(0.5))
            .overlay {
                if let symbol {
                    ArcadeSymbol(systemName: symbol)
                        .font(.system(size: frame.width * 0.32, weight: .bold))
                        .foregroundStyle(Arcade.green)
                } else if let text {
                    Text(text)
                        .font(Arcade.font(frame.width * 0.36))
                        .foregroundStyle(Arcade.green)
                }
            }
            .frame(width: frame.width, height: frame.height)
            .contentShape(Rectangle())
            .position(x: frame.midX, y: frame.midY)
    }
}

/// Calcula dónde va cada carta.
struct KlondikeLayout {
    /// Pilas que toca una carta soltada en `frame`, de la más cercana a la más lejana.
    func targets(near frame: CGRect) -> [KlondikePile] {
        var found: [(pile: KlondikePile, distance: CGFloat)] = []
        if frame.minY < tableauTop - cardH * 0.3 {
            for f in 0..<4 where foundationFrame(f).intersects(frame) {
                found.append((.foundation(f), abs(foundationFrame(f).midX - frame.midX)))
            }
        } else {
            for c in 0..<7 {
                let distance = abs(columnFrame(c).midX - frame.midX)
                if distance < cardW { found.append((.tableau(c, 0), distance)) }
            }
        }
        return found.sorted { $0.distance < $1.distance }.map(\.pile)
    }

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
            // Las columnas se abren si sobra alto y se aprietan si falta.
            let base = CGFloat(downs) * cardH * 0.13 + CGFloat(ups) * cardH * 0.3
            let open = base > 0 ? min(1.5, max(1, available / base)) : 1
            var downStep = cardH * 0.13 * open
            var upStep = cardH * 0.3 * open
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
        ZStack {
            if card.faceUp {
                Rectangle()
                    .fill(.white)
                let ink = card.isRed ? Color(hex: 0xD8002A) : Color.black
                VStack(alignment: .leading, spacing: 0) {
                    Text(card.rankText)
                        .font(Arcade.font(width * 0.34))
                    KlondikeSuit(suit: card.suit).frame(width: width * 0.26, height: width * 0.26)
                }
                .foregroundStyle(ink)
                .padding(.leading, width * 0.08)
                .padding(.top, width * 0.04)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                KlondikeSuit(suit: card.suit)
                    .frame(width: width * 0.5, height: width * 0.5)
                    .foregroundStyle(ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, width * 0.08)
                    .padding(.bottom, width * 0.08)
            } else {
                Rectangle()
                    .fill(Arcade.red)
                Rectangle()
                    .strokeBorder(.white, lineWidth: max(2, width * 0.04))
                    .padding(width * 0.06)
                KlondikeSuit(suit: 2)
                    .frame(width: width * 0.4, height: width * 0.4)
                    .foregroundStyle(Arcade.yellow)
            }
        }
        .overlay(
            Rectangle()
                .strokeBorder(selected ? Arcade.cyan : Color.black, lineWidth: selected ? 5 : 2)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.faceUp ? "\(card.rankText) de \(Self.suitName(card.suit))" : "Carta boca abajo")
    }

    static func suitName(_ suit: Int) -> String {
        ["picas", "corazones", "diamantes", "tréboles"][suit]
    }
}

/// Palo de la baraja en píxeles: 0 picas, 1 corazones, 2 diamantes, 3 tréboles.
struct KlondikeSuit: Shape {
    let suit: Int

    private static let sprites = [
        ["...#...", "..###..", ".#####.", "#######", "#######", "...#...", "..###.."],
        [".##.##.", "#######", "#######", "#######", ".#####.", "..###..", "...#..."],
        ["...#...", "..###..", ".#####.", "#######", ".#####.", "..###..", "...#..."],
        ["..###..", "..###..", "##.#.##", "#######", "##.#.##", "...#...", "..###.."],
    ]

    func path(in rect: CGRect) -> Path {
        let px = min(rect.width, rect.height) / 7
        var path = Path()
        for (y, row) in Self.sprites[suit].enumerated() {
            for (x, c) in row.enumerated() where c == "#" {
                path.addRect(CGRect(x: rect.minX + CGFloat(x) * px, y: rect.minY + CGFloat(y) * px, width: px + 0.2, height: px + 0.2))
            }
        }
        return path
    }
}
