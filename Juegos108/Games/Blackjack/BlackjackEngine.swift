import Foundation

// MARK: - Cartas

/// Una carta de la baraja francesa. `id` es único dentro del zapato (para animar).
struct BlackjackCard: Identifiable, Hashable {
    let id: Int
    /// 0 ♠, 1 ♥, 2 ♦, 3 ♣
    let suit: Int
    /// 1 (A) … 13 (K)
    let rank: Int

    var isRed: Bool { suit == 1 || suit == 2 }

    /// Valor para sumar: el As cuenta 1 aquí (la mano decide si vale 11).
    var value: Int { min(rank, 10) }

    var rankText: String {
        switch rank {
        case 1: "A"
        case 11: "J"
        case 12: "Q"
        case 13: "K"
        default: "\(rank)"
        }
    }

    var suitName: String { ["picas", "corazones", "diamantes", "tréboles"][suit] }

    /// Conteo Hi-Lo: lo que cualquiera en la mesa puede llevar mirando las cartas que salen.
    var hiLo: Int {
        switch value {
        case 2...6: 1
        case 7...9: 0
        default: -1
        }
    }
}

/// Mano de blackjack.
struct BlackjackHand: Equatable {
    var cards: [BlackjackCard] = []

    private var hardTotal: Int { cards.reduce(0) { $0 + $1.value } }
    private var hasAce: Bool { cards.contains { $0.rank == 1 } }

    /// La mejor suma: un As vale 11 si no se pasa de 21.
    var total: Int {
        let hard = hardTotal
        return hasAce && hard + 10 <= 21 ? hard + 10 : hard
    }

    /// "Blanda": tiene un As que vale 11 y puede pedir sin pasarse.
    var isSoft: Bool { hasAce && hardTotal + 10 <= 21 }
    var isBlackjack: Bool { cards.count == 2 && total == 21 }
    var isBust: Bool { total > 21 }

    /// Texto de la suma: "7/17" mientras el As puede valer 1 u 11.
    var totalText: String {
        if cards.isEmpty { return "" }
        if isBlackjack { return "21" }
        return isSoft && total < 21 ? "\(total - 10)/\(total)" : "\(total)"
    }
}

// MARK: - Zapato

/// Varias barajas juntas, revueltas con Fisher-Yates (`shuffle(using:)`) y el generador que se le pase.
/// En el juego es `SystemRandomNumberGenerator`: el azar del sistema, sin semillas ni trucos.
/// Nadie (ni el bot) puede ver qué carta sigue: solo se sacan de arriba.
struct BlackjackShoe {
    static let decks = 4
    static var size: Int { decks * 52 }

    private(set) var cards: [BlackjackCard] = []
    /// Se revuelve de nuevo al quedar menos de esta cantidad (al empezar una mano).
    static var cutCard: Int { size / 4 }
    private var generation = 0

    init<R: RandomNumberGenerator>(using rng: inout R) {
        refill(using: &rng)
    }

    var remaining: Int { cards.count }
    var needsShuffle: Bool { cards.count < Self.cutCard }

    /// Junta todas las barajas y las revuelve.
    mutating func refill<R: RandomNumberGenerator>(using rng: inout R) {
        generation += 1
        let base = generation * 1000
        var fresh = (0..<Self.size).map { i in
            BlackjackCard(id: base + i, suit: (i / 13) % 4, rank: i % 13 + 1)
        }
        fresh.shuffle(using: &rng)
        cards = fresh
    }

    /// La carta de arriba.
    mutating func draw<R: RandomNumberGenerator>(using rng: inout R) -> BlackjackCard {
        if cards.isEmpty { refill(using: &rng) }
        return cards.removeLast()
    }
}

// MARK: - Mesa

/// Quién recibe una carta.
enum BlackjackSeat: Equatable {
    case player(Int)
    case dealer
}

/// Lo que puede hacer un jugador en su turno.
enum BlackjackAction: Equatable {
    case hit, stand, double
}

/// Cómo terminó la mano de un jugador y cuántas fichas gana (o pierde).
enum BlackjackResult: Equatable {
    case blackjack(Int)
    case win(Int)
    case push
    case lose(Int)
    case bust(Int)

    var delta: Int {
        switch self {
        case .blackjack(let n), .win(let n): n
        case .push: 0
        case .lose(let n), .bust(let n): -n
        }
    }

    var isWin: Bool { delta > 0 }

    var title: String {
        switch self {
        case .blackjack: "¡Blackjack!"
        case .win: "¡Ganaste!"
        case .push: "Empate"
        case .lose: "Gana la casa"
        case .bust: "Te pasaste"
        }
    }
}

/// Dos jugadores contra la casa. La casa juega siempre igual (pide hasta 16 y se planta en 17),
/// así que no favorece a nadie: el duelo es ver quién termina con más fichas.
///
/// Reglas: 4 barajas, la casa recibe su segunda carta después de que todos juegan (sin carta tapada),
/// blackjack paga 3 a 2, se puede doblar con las dos primeras cartas. Sin dividir ni seguro.
struct BlackjackTable {
    static let startingChips = 100
    static let handsPerMatch = 8
    static let betSizes = [10, 20, 50]

    private(set) var chips = [startingChips, startingChips]
    /// Mano en juego (empieza en 1 al repartir la primera).
    private(set) var handNumber = 0
    private(set) var shoe: BlackjackShoe
    private(set) var hands = [BlackjackHand(), BlackjackHand()]
    private(set) var dealer = BlackjackHand()
    private(set) var bets = [0, 0]
    private(set) var doubled = [false, false]
    private(set) var done = [false, false]
    private(set) var results: [BlackjackResult?] = [nil, nil]
    /// Conteo Hi-Lo de las cartas que se han visto desde la última revuelta.
    private(set) var runningCount = 0

    init<R: RandomNumberGenerator>(using rng: inout R) {
        shoe = BlackjackShoe(using: &rng)
    }

    // MARK: Apuestas

    /// Apuestas que puede hacer un jugador con sus fichas.
    func allowedBets(for player: Int) -> [Int] {
        Self.betSizes.filter { $0 <= chips[player] }
    }

    var handsLeft: Int { Self.handsPerMatch - handNumber }

    /// Termina al jugar todas las manos o si alguien ya no puede apostar.
    var isMatchOver: Bool {
        guard results.allSatisfy({ $0 != nil }) || handNumber == 0 else { return false }
        return handNumber >= Self.handsPerMatch || chips.contains { $0 < Self.betSizes[0] }
    }

    /// Quién tiene más fichas (`nil` = empate).
    var leader: Int? {
        chips[0] == chips[1] ? nil : (chips[0] > chips[1] ? 0 : 1)
    }

    /// Conteo verdadero: conteo por baraja que queda en el zapato.
    var trueCount: Double {
        let decksLeft = max(0.5, Double(shoe.remaining) / 52)
        return Double(runningCount) / decksLeft
    }

    // MARK: Reparto

    /// Empieza una mano nueva con estas apuestas. Revuelve si el zapato ya está bajo.
    mutating func beginHand<R: RandomNumberGenerator>(bets newBets: [Int], using rng: inout R) {
        precondition(newBets.count == 2)
        if shoe.needsShuffle {
            shoe.refill(using: &rng)
            runningCount = 0
        }
        handNumber += 1
        bets = zip(newBets, chips).map { bet, have in min(max(bet, 0), have) }
        hands = [BlackjackHand(), BlackjackHand()]
        dealer = BlackjackHand()
        doubled = [false, false]
        done = [false, false]
        results = [nil, nil]
    }

    /// Una carta, boca arriba, para `seat`.
    @discardableResult
    mutating func deal<R: RandomNumberGenerator>(to seat: BlackjackSeat, using rng: inout R) -> BlackjackCard {
        let card = shoe.draw(using: &rng)
        runningCount += card.hiLo
        switch seat {
        case .player(let i): hands[i].cards.append(card)
        case .dealer: dealer.cards.append(card)
        }
        return card
    }

    /// Orden del reparto inicial: una a cada jugador, una a la casa y otra a cada jugador.
    static let openingOrder: [BlackjackSeat] = [.player(0), .player(1), .dealer, .player(0), .player(1)]

    /// Reparte las cinco cartas de inicio de golpe (para pruebas y simulaciones).
    mutating func dealOpening<R: RandomNumberGenerator>(using rng: inout R) {
        for seat in Self.openingOrder { deal(to: seat, using: &rng) }
        closeNaturals()
    }

    /// Quien tiene blackjack ya no juega.
    mutating func closeNaturals() {
        for i in 0..<2 where hands[i].isBlackjack { done[i] = true }
    }

    // MARK: Jugadas

    func canDouble(_ player: Int) -> Bool {
        !done[player] && hands[player].cards.count == 2 && chips[player] >= bets[player] * 2
    }

    func canAct(_ player: Int) -> Bool { !done[player] && hands[player].cards.count >= 2 }

    /// Aplica una jugada. Devuelve la carta recibida, si hubo.
    @discardableResult
    mutating func apply<R: RandomNumberGenerator>(_ action: BlackjackAction, player: Int, using rng: inout R) -> BlackjackCard? {
        guard canAct(player) else { return nil }
        switch action {
        case .stand:
            done[player] = true
            return nil
        case .hit:
            let card = deal(to: .player(player), using: &rng)
            if hands[player].total >= 21 { done[player] = true }
            return card
        case .double:
            guard canDouble(player) else { return apply(.hit, player: player, using: &rng) }
            bets[player] *= 2
            doubled[player] = true
            let card = deal(to: .player(player), using: &rng)
            done[player] = true
            return card
        }
    }

    var playersDone: Bool { done.allSatisfy { $0 } }

    /// La casa pide mientras tenga menos de 17 (y algún jugador siga vivo).
    var dealerShouldDraw: Bool {
        guard playersDone else { return false }
        if dealer.cards.count < 2 { return true }
        let someoneAlive = hands.contains { !$0.isBust }
        return someoneAlive && dealer.total < 17
    }

    // MARK: Pago

    /// Paga la mano y deja los resultados en `results`.
    @discardableResult
    mutating func settle() -> [BlackjackResult] {
        let out = (0..<2).map { Self.result(hand: hands[$0], bet: bets[$0], dealer: dealer) }
        for i in 0..<2 { chips[i] += out[i].delta }
        results = out
        return out
    }

    static func result(hand: BlackjackHand, bet: Int, dealer: BlackjackHand) -> BlackjackResult {
        if hand.isBust { return .bust(bet) }
        if hand.isBlackjack { return dealer.isBlackjack ? .push : .blackjack(bet * 3 / 2) }
        if dealer.isBlackjack || (!dealer.isBust && dealer.total > hand.total) { return .lose(bet) }
        if dealer.isBust || hand.total > dealer.total { return .win(bet) }
        return .push
    }
}

// MARK: - Bot

/// Los bots solo ven lo que ve cualquiera en la mesa: sus cartas, la de la casa, las fichas y las
/// cartas que ya salieron. Nunca el zapato. Lo que cambia entre niveles es la estrategia.
enum BlackjackAI {
    /// Cuánto apostar.
    static func bet<R: RandomNumberGenerator>(
        difficulty: BotDifficulty, chips: Int, rivalChips: Int, handsLeft: Int, trueCount: Double, using rng: inout R
    ) -> Int {
        let allowed = BlackjackTable.betSizes.filter { $0 <= chips }
        guard let low = allowed.first, let high = allowed.last else { return 0 }
        switch difficulty {
        case .easy:
            return allowed.randomElement(using: &rng) ?? low
        case .medium:
            if rivalChips - chips > 40, handsLeft <= 2 { return high }
            return allowed.contains(20) ? 20 : low
        case .hard:
            let deficit = rivalChips - chips
            // Atrás y con pocas manos: hay que arriesgar.
            if deficit > 0, handsLeft <= 2 { return high }
            if deficit > 0, Double(deficit) > Double(handsLeft - 1) * 20 { return high }
            // Adelante por mucho: cuidar la ventaja.
            if -deficit >= 40 { return low }
            if trueCount >= 2 { return high }
            if trueCount >= 1, allowed.contains(20) { return 20 }
            return low
        }
    }

    /// Qué hacer con `hand` viendo la carta de la casa.
    static func action<R: RandomNumberGenerator>(
        difficulty: BotDifficulty, hand: BlackjackHand, dealerUp: BlackjackCard, canDouble: Bool, using rng: inout R
    ) -> BlackjackAction {
        switch difficulty {
        case .easy:
            // Como en la casa de un amigo: pide hasta 14 y a veces se arriesga con 15 o 16.
            if hand.total <= 14 { return .hit }
            if hand.total <= 16 { return Int.random(in: 0..<10, using: &rng) < 4 ? .hit : .stand }
            return .stand
        case .medium:
            return simple(hand: hand, up: upValue(dealerUp), canDouble: canDouble)
        case .hard:
            return basic(hand: hand, up: upValue(dealerUp), canDouble: canDouble)
        }
    }

    /// Valor de la carta de la casa: el As cuenta 11.
    static func upValue(_ card: BlackjackCard) -> Int { card.rank == 1 ? 11 : card.value }

    /// Reglas sencillas de memoria.
    static func simple(hand: BlackjackHand, up: Int, canDouble: Bool) -> BlackjackAction {
        let t = hand.total
        if hand.isSoft { return t <= 17 ? .hit : .stand }
        if t == 11 && canDouble { return .double }
        if t >= 17 { return .stand }
        if t >= 13 && up <= 6 { return .stand }
        return .hit
    }

    /// Estrategia básica completa (la casa se planta en 17, sin carta tapada, sin dividir).
    static func basic(hand: BlackjackHand, up: Int, canDouble: Bool) -> BlackjackAction {
        let t = hand.total
        func doubleOr(_ other: BlackjackAction) -> BlackjackAction { canDouble ? .double : other }
        if hand.isSoft {
            switch t {
            case ...14: return (5...6).contains(up) ? doubleOr(.hit) : .hit
            case 15, 16: return (4...6).contains(up) ? doubleOr(.hit) : .hit
            case 17: return (3...6).contains(up) ? doubleOr(.hit) : .hit
            case 18:
                if (3...6).contains(up) { return doubleOr(.stand) }
                return up >= 9 ? .hit : .stand
            default: return .stand
            }
        }
        switch t {
        case ...8: return .hit
        case 9: return (3...6).contains(up) ? doubleOr(.hit) : .hit
        case 10: return up <= 9 ? doubleOr(.hit) : .hit
        case 11: return up <= 10 ? doubleOr(.hit) : .hit
        case 12: return (4...6).contains(up) ? .stand : .hit
        case 13...16: return up <= 6 ? .stand : .hit
        default: return .stand
        }
    }
}
