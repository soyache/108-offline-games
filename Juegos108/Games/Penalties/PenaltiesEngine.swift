import Foundation

/// Zonas del arco: 0 1 2 arriba (izquierda, centro, derecha) y 3 4 5 abajo.
/// Izquierda/derecha vistas desde el que patea.
struct PenaltyZone: Hashable, Codable {
    let index: Int

    init(_ index: Int) { self.index = max(0, min(5, index)) }
    init(column: Int, row: Int) { self.init(row * 3 + column) }

    var column: Int { index % 3 }
    var row: Int { index / 3 }
    var isTop: Bool { row == 0 }
    var isCorner: Bool { column != 1 }

    static let all = (0..<6).map(PenaltyZone.init)
}

enum PenaltyResult: Equatable {
    case goal
    case saved
    /// Se fue por arriba o pegó en el poste.
    case missed

    var isGoal: Bool { self == .goal }
}

enum PenaltyRules {
    /// Probabilidad de fallar (afuera/poste) según la zona: arriba en las esquinas es más riesgoso.
    static func missChance(_ shot: PenaltyZone) -> Double {
        switch (shot.isTop, shot.isCorner) {
        case (true, true): 0.16
        case (true, false): 0.08
        case (false, true): 0.05
        case (false, false): 0.02
        }
    }

    /// Probabilidad de que el portero ataje si se lanzó a `dive`.
    static func saveChance(shot: PenaltyZone, dive: PenaltyZone) -> Double {
        if shot == dive { return shot.isTop && shot.isCorner ? 0.7 : 0.88 }
        if shot.column == dive.column { return 0.4 }
        // El portero en el centro llega un poco a los costados de abajo.
        if dive.column == 1, !shot.isTop, abs(shot.column - dive.column) == 1 { return 0.12 }
        return 0
    }

    static func resolve(shot: PenaltyZone, dive: PenaltyZone, using rng: inout some RandomNumberGenerator) -> PenaltyResult {
        if Double.random(in: 0..<1, using: &rng) < missChance(shot) { return .missed }
        if Double.random(in: 0..<1, using: &rng) < saveChance(shot: shot, dive: dive) { return .saved }
        return .goal
    }
}

/// Tanda de penales: 5 tiros por jugador y después muerte súbita.
struct PenaltyShootout: Equatable {
    static let regulationKicks = 5

    /// Quién patea primero.
    let firstKicker: Int
    /// Resultado de cada tiro, por jugador.
    private(set) var kicks: [[Bool]] = [[], []]

    init(firstKicker: Int) { self.firstKicker = firstKicker }

    var goals: [Int] { kicks.map { $0.filter { $0 }.count } }
    var totalKicks: Int { kicks[0].count + kicks[1].count }

    /// Quién patea ahora.
    var kicker: Int { totalKicks % 2 == 0 ? firstKicker : 1 - firstKicker }
    var keeper: Int { 1 - kicker }

    /// Número de ronda actual (1, 2, …).
    var round: Int { totalKicks / 2 + 1 }
    var isSuddenDeath: Bool { round > Self.regulationKicks }

    mutating func record(goal: Bool) {
        guard winner == nil else { return }
        kicks[kicker].append(goal)
    }

    /// Ganador, en cuanto ya no hay forma de alcanzarlo.
    var winner: Int? {
        let g = goals
        let n = Self.regulationKicks
        if kicks[0].count <= n && kicks[1].count <= n && !(kicks[0].count == n && kicks[1].count == n) {
            // Tanda regular: ¿alguien ya no puede alcanzar al otro?
            for p in 0..<2 {
                let remainingOther = n - kicks[1 - p].count
                if g[p] > g[1 - p] + remainingOther { return p }
            }
            return nil
        }
        // Al terminar los 5 (o en muerte súbita), solo se decide con rondas completas.
        guard kicks[0].count == kicks[1].count else { return nil }
        if g[0] != g[1] { return g[0] > g[1] ? 0 : 1 }
        return nil
    }
}

/// La computadora, como pateador o como portero. Aprende de lo que hace el rival.
enum PenaltyAI {
    static func shoot(difficulty: BotDifficulty, keeperDives: [PenaltyZone], using rng: inout some RandomNumberGenerator) -> PenaltyZone {
        switch difficulty {
        case .easy:
            return PenaltyZone.all.randomElement(using: &rng)!
        case .medium:
            // Prefiere abajo en las esquinas (seguro y difícil de atajar).
            let weights: [Double] = [1, 0.6, 1, 2.2, 0.8, 2.2]
            return pick(weights: weights, using: &rng)
        case .hard:
            // Evita las columnas a las que más se lanza el portero.
            var colCount = [1.0, 1.0, 1.0]
            for d in keeperDives { colCount[d.column] += 1 }
            var weights = [Double]()
            for z in PenaltyZone.all {
                let avoid = 1 / colCount[z.column]
                let safe = 1 - PenaltyRules.missChance(z)
                weights.append(avoid * avoid * safe * (z.isCorner ? 1.6 : 0.7))
            }
            return pick(weights: weights, using: &rng)
        }
    }

    static func dive(difficulty: BotDifficulty, shots: [PenaltyZone], using rng: inout some RandomNumberGenerator) -> PenaltyZone {
        switch difficulty {
        case .easy:
            return PenaltyZone.all.randomElement(using: &rng)!
        case .medium:
            let weights: [Double] = [0.8, 0.5, 0.8, 1.6, 1.0, 1.6]
            return pick(weights: weights, using: &rng)
        case .hard:
            // Se lanza hacia donde el rival suele patear, con algo de azar.
            var weights = [Double](repeating: 1, count: 6)
            for (k, s) in shots.enumerated() {
                let recency = 1 + Double(k) / Double(max(1, shots.count))
                weights[s.index] += 2.2 * recency
                for z in PenaltyZone.all where z.column == s.column && z != s { weights[z.index] += 0.8 }
            }
            weights[3] += 0.6; weights[5] += 0.6
            return pick(weights: weights, using: &rng)
        }
    }

    static func pick(weights: [Double], using rng: inout some RandomNumberGenerator) -> PenaltyZone {
        let total = weights.reduce(0, +)
        var r = Double.random(in: 0..<total, using: &rng)
        for (i, w) in weights.enumerated() {
            r -= w
            if r < 0 { return PenaltyZone(i) }
        }
        return PenaltyZone(weights.count - 1)
    }
}
