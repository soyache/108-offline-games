import Foundation

struct KlondikeCard: Identifiable, Hashable {
    /// 0…51, estable durante la partida (para animar).
    let id: Int
    /// 0 ♠, 1 ♥, 2 ♦, 3 ♣
    let suit: Int
    /// 1 (A) … 13 (K)
    let rank: Int
    var faceUp = false

    var isRed: Bool { suit == 1 || suit == 2 }

    var suitSymbol: String { ["♠", "♥", "♦", "♣"][suit] }

    var rankText: String {
        switch rank {
        case 1: "A"
        case 11: "J"
        case 12: "Q"
        case 13: "K"
        default: "\(rank)"
        }
    }

    static func fullDeck() -> [KlondikeCard] {
        (0..<52).map { KlondikeCard(id: $0, suit: $0 / 13, rank: $0 % 13 + 1) }
    }
}

/// Dónde está (o a dónde va) una carta.
enum KlondikePile: Hashable {
    case stock
    case waste
    case foundation(Int)
    /// Columna y posición de la carta dentro de la columna.
    case tableau(Int, Int)
}

/// Reglas del Solitario Klondike.
struct KlondikeBoard {
    let drawCount: Int
    private(set) var stock: [KlondikeCard] = []
    private(set) var waste: [KlondikeCard] = []
    private(set) var foundations: [[KlondikeCard]] = Array(repeating: [], count: 4)
    private(set) var tableau: [[KlondikeCard]] = Array(repeating: [], count: 7)
    private(set) var score = 0
    private(set) var moves = 0
    private(set) var recycles = 0

    init(drawCount: Int = 1, deck: [KlondikeCard] = KlondikeCard.fullDeck().shuffled()) {
        self.drawCount = drawCount
        var deck = deck
        for col in 0..<7 {
            for row in 0...col {
                var card = deck.removeLast()
                card.faceUp = row == col
                tableau[col].append(card)
            }
        }
        stock = deck.reversed()
    }

    var isWon: Bool { foundations.allSatisfy { $0.count == 13 } }

    /// Todo destapado y sin mazo: se puede terminar solo.
    var canAutoComplete: Bool {
        stock.isEmpty && waste.isEmpty && tableau.allSatisfy { $0.allSatisfy(\.faceUp) } && !isWon
    }

    // MARK: Reglas

    func canPlaceOnFoundation(_ card: KlondikeCard, _ f: Int) -> Bool {
        let pile = foundations[f]
        if let top = pile.last { return top.suit == card.suit && card.rank == top.rank + 1 }
        return card.rank == 1
    }

    func canPlaceOnTableau(_ card: KlondikeCard, _ col: Int) -> Bool {
        guard let top = tableau[col].last else { return card.rank == 13 }
        return top.faceUp && top.isRed != card.isRed && card.rank == top.rank - 1
    }

    /// Cartas que se moverían desde `pile`.
    func cards(at pile: KlondikePile) -> [KlondikeCard] {
        switch pile {
        case .stock: return []
        case .waste: return waste.last.map { [$0] } ?? []
        case .foundation(let f): return foundations[f].last.map { [$0] } ?? []
        case .tableau(let c, let i):
            guard tableau[c].indices.contains(i), tableau[c][i].faceUp else { return [] }
            return Array(tableau[c][i...])
        }
    }

    // MARK: Jugadas

    /// Roba del mazo (o lo recicla si está vacío).
    mutating func draw() {
        if stock.isEmpty {
            guard !waste.isEmpty else { return }
            stock = waste.reversed().map { var c = $0; c.faceUp = false; return c }
            waste = []
            recycles += 1
            if drawCount == 1 { score = max(0, score - 100) }
        } else {
            for _ in 0..<min(drawCount, stock.count) {
                var c = stock.removeLast()
                c.faceUp = true
                waste.append(c)
            }
        }
        moves += 1
    }

    /// Mueve `from` a la fundación `f`. Devuelve `true` si fue posible.
    @discardableResult
    mutating func move(_ from: KlondikePile, toFoundation f: Int) -> Bool {
        let moving = cards(at: from)
        guard moving.count == 1, canPlaceOnFoundation(moving[0], f) else { return false }
        if case .foundation(let src) = from, src == f { return false }
        remove(from)
        foundations[f].append(moving[0])
        if case .foundation = from {} else { score += 10 }
        finishMove()
        return true
    }

    @discardableResult
    mutating func move(_ from: KlondikePile, toTableau col: Int) -> Bool {
        let moving = cards(at: from)
        guard let first = moving.first, canPlaceOnTableau(first, col) else { return false }
        if case .tableau(let src, _) = from, src == col { return false }
        remove(from)
        tableau[col].append(contentsOf: moving)
        switch from {
        case .waste: score += 5
        case .foundation: score = max(0, score - 15)
        default: break
        }
        finishMove()
        return true
    }

    /// Jugada automática al tocar una carta: primero a la fundación, luego a la mejor columna.
    @discardableResult
    mutating func autoMove(_ from: KlondikePile) -> Bool {
        let moving = cards(at: from)
        guard let first = moving.first else { return false }
        if moving.count == 1, !isFoundation(from) {
            for f in 0..<4 where canPlaceOnFoundation(first, f) {
                return move(from, toFoundation: f)
            }
        }
        // Un rey que ya está al fondo de una columna no gana nada moviéndose a otra vacía.
        let isBaseKing: Bool = {
            if case .tableau(_, let i) = from { return i == 0 && first.rank == 13 }
            return false
        }()
        let targets = (0..<7).sorted { a, b in
            // Prefiere columnas con cartas antes que vacías.
            (tableau[a].isEmpty ? 1 : 0) < (tableau[b].isEmpty ? 1 : 0)
        }
        for col in targets where canPlaceOnTableau(first, col) {
            if tableau[col].isEmpty, isBaseKing { continue }
            if case .tableau(let src, _) = from, src == col { continue }
            return move(from, toTableau: col)
        }
        return false
    }

    /// Siguiente carta que puede subir a una fundación (para terminar solo).
    mutating func autoCompleteStep() -> Bool {
        for col in 0..<7 where !tableau[col].isEmpty {
            let pile = KlondikePile.tableau(col, tableau[col].count - 1)
            for f in 0..<4 where canPlaceOnFoundation(tableau[col].last!, f) {
                return move(pile, toFoundation: f)
            }
        }
        return false
    }

    private func isFoundation(_ pile: KlondikePile) -> Bool {
        if case .foundation = pile { return true }
        return false
    }

    private mutating func remove(_ pile: KlondikePile) {
        switch pile {
        case .stock: break
        case .waste: waste.removeLast()
        case .foundation(let f): foundations[f].removeLast()
        case .tableau(let c, let i): tableau[c].removeSubrange(i...)
        }
    }

    private mutating func finishMove() {
        moves += 1
        for c in 0..<7 {
            if let last = tableau[c].last, !last.faceUp {
                tableau[c][tableau[c].count - 1].faceUp = true
                score += 5
            }
        }
    }
}
