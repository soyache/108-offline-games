import Foundation

struct MemoryMatchCard: Identifiable, Hashable {
    let id: Int
    /// Las dos cartas de una pareja comparten `face`.
    let face: Int
    var isFaceUp = false
    var isMatched = false
}

/// Reglas de Memoria: voltea dos cartas; si son iguales se quedan, si no se vuelven a tapar.
struct MemoryMatchBoard {
    private(set) var cards: [MemoryMatchCard]
    /// Índices de las cartas volteadas en este turno (0, 1 o 2).
    private(set) var open: [Int] = []
    private(set) var moves = 0
    private(set) var streak = 0
    private(set) var bestStreak = 0

    init(pairs: Int, faces: [Int]? = nil, shuffled: Bool = true) {
        let chosen = faces ?? Array(0..<pairs)
        var deck: [MemoryMatchCard] = []
        for (n, face) in chosen.prefix(pairs).enumerated() {
            deck.append(MemoryMatchCard(id: n * 2, face: face))
            deck.append(MemoryMatchCard(id: n * 2 + 1, face: face))
        }
        cards = shuffled ? deck.shuffled() : deck
    }

    var pairs: Int { cards.count / 2 }
    var matchedPairs: Int { cards.filter(\.isMatched).count / 2 }
    var isComplete: Bool { cards.allSatisfy(\.isMatched) }
    /// Hay dos cartas destapadas esperando a taparse.
    var needsResolve: Bool { open.count == 2 }

    enum FlipResult: Equatable { case ignored, first, match, miss }

    mutating func flip(_ i: Int) -> FlipResult {
        guard cards.indices.contains(i), open.count < 2, !cards[i].isFaceUp, !cards[i].isMatched else { return .ignored }
        cards[i].isFaceUp = true
        open.append(i)
        guard open.count == 2 else { return .first }
        moves += 1
        let a = open[0], b = open[1]
        if cards[a].face == cards[b].face {
            cards[a].isMatched = true
            cards[b].isMatched = true
            open = []
            streak += 1
            bestStreak = max(bestStreak, streak)
            return .match
        }
        streak = 0
        return .miss
    }

    /// Tapa las dos cartas de un fallo.
    mutating func resolveMiss() {
        for i in open { cards[i].isFaceUp = false }
        open = []
    }
}
