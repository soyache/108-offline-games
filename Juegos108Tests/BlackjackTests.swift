import Foundation
import Testing
@testable import Juegos108

/// Generador con semilla, solo para que las pruebas se repitan igual. El juego usa el azar del sistema.
private struct BlackjackTestRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private func card(_ rank: Int, suit: Int = 0) -> BlackjackCard { BlackjackCard(id: rank * 10 + suit, suit: suit, rank: rank) }
private func hand(_ ranks: Int...) -> BlackjackHand {
    BlackjackHand(cards: ranks.enumerated().map { BlackjackCard(id: $0.offset, suit: $0.offset % 4, rank: $0.element) })
}

struct BlackjackTests {
    // MARK: Manos

    @Test func elAsValeOnceSiNoSePasa() {
        #expect(hand(1, 6).total == 17)
        #expect(hand(1, 6).isSoft)
        #expect(hand(1, 6).totalText == "7/17")
        #expect(hand(1, 6, 9).total == 16)
        #expect(!hand(1, 6, 9).isSoft)
        #expect(hand(1, 1, 9).total == 21)
        #expect(hand(13, 12).total == 20)
    }

    @Test func blackjackSoloConDosCartas() {
        #expect(hand(1, 13).isBlackjack)
        #expect(hand(1, 10).totalText == "21")
        #expect(!hand(7, 7, 7).isBlackjack)
        #expect(hand(10, 6, 9).isBust)
    }

    // MARK: Zapato

    @Test func elZapatoTieneCuatroBarajasCompletas() {
        var rng = BlackjackTestRNG(state: 1)
        let shoe = BlackjackShoe(using: &rng)
        #expect(shoe.cards.count == 208)
        #expect(Set(shoe.cards.map(\.id)).count == 208)
        for suit in 0..<4 {
            for rank in 1...13 {
                #expect(shoe.cards.filter { $0.suit == suit && $0.rank == rank }.count == 4)
            }
        }
    }

    @Test func cadaRevueltaEsDistinta() {
        var rng = SystemRandomNumberGenerator()
        let orden = { (shoe: BlackjackShoe) in shoe.cards.map { $0.suit * 13 + $0.rank } }
        #expect(orden(BlackjackShoe(using: &rng)) != orden(BlackjackShoe(using: &rng)))
    }

    /// Sin trampas: la primera carta del zapato sale con la misma frecuencia sea cual sea su valor.
    @Test func elAzarEsParejo() {
        var rng = SystemRandomNumberGenerator()
        var counts = [Int](repeating: 0, count: 14)
        let trials = 13_000
        for _ in 0..<trials {
            var shoe = BlackjackShoe(using: &rng)
            counts[shoe.draw(using: &rng).rank] += 1
        }
        let expected = Double(trials) / 13
        let chi = (1...13).reduce(0.0) { $0 + pow(Double(counts[$1]) - expected, 2) / expected }
        // 12 grados de libertad: pasar de 40 tiene probabilidad menor a 1 en 10 000.
        #expect(chi < 40, "chi² = \(chi), conteos \(counts)")
    }

    @Test func seRevuelveAlQuedarPocas() {
        var rng = BlackjackTestRNG(state: 7)
        var table = BlackjackTable(using: &rng)
        var shuffled = false
        for _ in 0..<60 {
            table.beginHand(bets: [10, 10], using: &rng)
            if table.shoe.remaining == 208 { shuffled = true }
            table.dealOpening(using: &rng)
        }
        #expect(shuffled)
        #expect(table.shoe.remaining > 0)
    }

    // MARK: Pago

    @Test func pagos() {
        let dealer19 = hand(10, 9)
        #expect(BlackjackTable.result(hand: hand(1, 13), bet: 20, dealer: dealer19) == .blackjack(30))
        #expect(BlackjackTable.result(hand: hand(1, 13), bet: 20, dealer: hand(1, 12)) == .push)
        #expect(BlackjackTable.result(hand: hand(10, 10), bet: 20, dealer: dealer19) == .win(20))
        #expect(BlackjackTable.result(hand: hand(10, 9), bet: 20, dealer: dealer19) == .push)
        #expect(BlackjackTable.result(hand: hand(10, 8), bet: 20, dealer: dealer19) == .lose(20))
        #expect(BlackjackTable.result(hand: hand(10, 6, 9), bet: 20, dealer: hand(10, 6, 8)) == .bust(20))
        #expect(BlackjackTable.result(hand: hand(10, 2), bet: 50, dealer: hand(10, 6, 8)) == .win(50))
        #expect(BlackjackTable.result(hand: hand(7, 7, 7), bet: 10, dealer: hand(1, 10)) == .lose(10))
    }

    @Test func doblarDuplicaLaApuestaYDaUnaSolaCarta() {
        var rng = BlackjackTestRNG(state: 3)
        var table = BlackjackTable(using: &rng)
        table.beginHand(bets: [20, 10], using: &rng)
        table.dealOpening(using: &rng)
        guard table.canDouble(0) else { return }
        table.apply(.double, player: 0, using: &rng)
        #expect(table.bets[0] == 40)
        #expect(table.hands[0].cards.count == 3)
        #expect(table.done[0])
    }

    @Test func noSeApuestaMasDeLoQueSeTiene() {
        var rng = BlackjackTestRNG(state: 5)
        var table = BlackjackTable(using: &rng)
        table.beginHand(bets: [500, 10], using: &rng)
        #expect(table.bets[0] == BlackjackTable.startingChips)
        #expect(table.allowedBets(for: 0) == [10, 20, 50])
    }

    @Test func laCasaSePlantaEn17() {
        var rng = BlackjackTestRNG(state: 11)
        for _ in 0..<200 {
            var table = BlackjackTable(using: &rng)
            table.beginHand(bets: [10, 10], using: &rng)
            table.dealOpening(using: &rng)
            table.apply(.stand, player: 0, using: &rng)
            table.apply(.stand, player: 1, using: &rng)
            while table.dealerShouldDraw { table.deal(to: .dealer, using: &rng) }
            #expect(table.dealer.total >= 17)
            let beforeLast = BlackjackHand(cards: Array(table.dealer.cards.dropLast()))
            #expect(table.dealer.cards.count <= 2 || beforeLast.total < 17)
        }
    }

    // MARK: Bots

    @Test func estrategiaBasica() {
        func act(_ h: BlackjackHand, _ up: Int, double: Bool = true) -> BlackjackAction {
            BlackjackAI.basic(hand: h, up: up, canDouble: double)
        }
        #expect(act(hand(6, 5), 6) == .double)
        #expect(act(hand(6, 5), 11) == .hit)
        #expect(act(hand(10, 6), 10) == .hit)
        #expect(act(hand(10, 6), 5) == .stand)
        #expect(act(hand(10, 2), 3) == .hit)
        #expect(act(hand(10, 2), 4) == .stand)
        #expect(act(hand(1, 7), 9) == .hit)
        #expect(act(hand(1, 7), 4) == .double)
        #expect(act(hand(1, 7), 4, double: false) == .stand)
        #expect(act(hand(10, 7), 11) == .stand)
    }

    @Test func losBotsApuestanLoPermitido() {
        var rng = BlackjackTestRNG(state: 9)
        for d in BotDifficulty.allCases {
            for chips in [10, 25, 60, 200] {
                let bet = BlackjackAI.bet(difficulty: d, chips: chips, rivalChips: 100, handsLeft: 3, trueCount: 2.5, using: &rng)
                #expect(bet >= 10 && bet <= chips && BlackjackTable.betSizes.contains(bet))
            }
        }
    }

    /// Partidas completas bot contra bot: siempre terminan, las fichas cuadran y el difícil le gana al fácil
    /// en el largo plazo (sin trucos: solo con mejor estrategia).
    @Test func partidasCompletas() {
        var rng = BlackjackTestRNG(state: 2026)
        var hardWins = 0, easyWins = 0
        for _ in 0..<400 {
            var table = BlackjackTable(using: &rng)
            let levels: [BotDifficulty] = [.hard, .easy]
            var hands = 0
            while !table.isMatchOver {
                let bets = (0..<2).map { i in
                    BlackjackAI.bet(difficulty: levels[i], chips: table.chips[i], rivalChips: table.chips[1 - i],
                                    handsLeft: table.handsLeft, trueCount: table.trueCount, using: &rng)
                }
                let before = table.chips
                table.beginHand(bets: bets, using: &rng)
                table.dealOpening(using: &rng)
                let up = table.dealer.cards[0]
                for i in 0..<2 {
                    var guardrail = 0
                    while table.canAct(i), guardrail < 12 {
                        let a = BlackjackAI.action(difficulty: levels[i], hand: table.hands[i], dealerUp: up,
                                                   canDouble: table.canDouble(i), using: &rng)
                        table.apply(a, player: i, using: &rng)
                        guardrail += 1
                    }
                    #expect(!table.canAct(i))
                }
                while table.dealerShouldDraw { table.deal(to: .dealer, using: &rng) }
                let results = table.settle()
                for i in 0..<2 { #expect(table.chips[i] == before[i] + results[i].delta) }
                hands += 1
                #expect(hands <= BlackjackTable.handsPerMatch)
            }
            #expect(table.chips.allSatisfy { $0 >= 0 })
            if table.leader == 0 { hardWins += 1 } else if table.leader == 1 { easyWins += 1 }
        }
        #expect(hardWins > easyWins, "difícil \(hardWins) vs fácil \(easyWins)")
    }
}
