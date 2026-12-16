import Foundation

/// Mano de Piedra, papel o tijera.
enum RPSHand: Int, CaseIterable, Codable {
    case rock, paper, scissors

    var emoji: String {
        switch self {
        case .rock: "✊"
        case .paper: "✋"
        case .scissors: "✌️"
        }
    }

    var title: String {
        switch self {
        case .rock: "Piedra"
        case .paper: "Papel"
        case .scissors: "Tijera"
        }
    }

    /// La mano que le gana a esta.
    var beatenBy: RPSHand {
        switch self {
        case .rock: .paper
        case .paper: .scissors
        case .scissors: .rock
        }
    }

    func beats(_ other: RPSHand) -> Bool { other.beatenBy == self }

    /// 0 si gana `a`, 1 si gana `b`, `nil` si empatan.
    static func winner(_ a: RPSHand, _ b: RPSHand) -> Int? {
        if a == b { return nil }
        return a.beats(b) ? 0 : 1
    }
}

/// Marcador de la partida: gana quien llegue primero a `target` rondas.
struct RPSMatch: Equatable {
    static let defaultTarget = 3
    var target = RPSMatch.defaultTarget
    private(set) var wins = [0, 0]
    /// Jugadas de cada ronda (incluye empates), en orden.
    private(set) var rounds: [[RPSHand]] = []

    init(target: Int = RPSMatch.defaultTarget) {
        self.target = target
    }

    var winner: Int? { wins.firstIndex(where: { $0 >= target }) }

    /// Registra una ronda y devuelve quién la ganó (`nil` = empate).
    @discardableResult
    mutating func play(_ a: RPSHand, _ b: RPSHand) -> Int? {
        guard winner == nil else { return nil }
        rounds.append([a, b])
        let w = RPSHand.winner(a, b)
        if let w { wins[w] += 1 }
        return w
    }

    /// Historial de manos de un jugador.
    func hands(of player: Int) -> [RPSHand] { rounds.map { $0[player] } }
}

/// La computadora. Nunca mira la mano del rival de esta ronda: solo el historial.
enum RPSAI {
    static func choose(
        difficulty: BotDifficulty,
        opponentHistory: [RPSHand],
        myHistory: [RPSHand],
        using rng: inout some RandomNumberGenerator
    ) -> RPSHand {
        let random = RPSHand.allCases.randomElement(using: &rng)!
        switch difficulty {
        case .easy:
            return random
        case .medium:
            // Le gana a la mano que el rival más usa, con bastante azar.
            guard opponentHistory.count >= 2, Double.random(in: 0..<1, using: &rng) < 0.6 else { return random }
            return mostLikely(frequencies(opponentHistory)).beatenBy
        case .hard:
            guard !opponentHistory.isEmpty, Double.random(in: 0..<1, using: &rng) < 0.85 else { return random }
            return predict(opponentHistory: opponentHistory, myHistory: myHistory).beatenBy
        }
    }

    /// Predicción del bot difícil: cadena de Markov sobre la última mano del rival,
    /// más el patrón humano típico "el que pierde cambia a lo que le habría ganado".
    static func predict(opponentHistory: [RPSHand], myHistory: [RPSHand]) -> RPSHand {
        var score = [Double](repeating: 0, count: 3)
        // Frecuencia general (peso bajo).
        for (i, f) in frequencies(opponentHistory).enumerated() { score[i] += f * 0.5 }
        // Transiciones después de la misma mano anterior.
        if let last = opponentHistory.last, opponentHistory.count >= 2 {
            for k in 1..<opponentHistory.count where opponentHistory[k - 1] == last {
                score[opponentHistory[k].rawValue] += 1.5
            }
        }
        // Si el rival acaba de perder, suele pasar a la mano que le habría ganado a la mía.
        if let theirs = opponentHistory.last, let mine = myHistory.last, mine.beats(theirs) {
            score[mine.beatenBy.rawValue] += 1.2
        }
        // Si acaba de ganar, suele repetir.
        if let theirs = opponentHistory.last, let mine = myHistory.last, theirs.beats(mine) {
            score[theirs.rawValue] += 1.0
        }
        return RPSHand(rawValue: score.indices.max(by: { score[$0] < score[$1] })!)!
    }

    static func frequencies(_ history: [RPSHand]) -> [Double] {
        var counts = [Double](repeating: 0, count: 3)
        for h in history { counts[h.rawValue] += 1 }
        return counts
    }

    private static func mostLikely(_ f: [Double]) -> RPSHand {
        RPSHand(rawValue: f.indices.max(by: { f[$0] < f[$1] })!)!
    }
}
