import Foundation
import Testing
@testable import Juegos108

private func guest(_ n: Int) -> Player {
    Player(id: "g\(n)", name: "Jugador \(n)", colorChoice: n == 1 ? .rojo : .azul, emoji: "", participant: .guest(n))
}

private func bot(_ d: BotDifficulty) -> Player {
    Player(id: "bot", name: d.botName, colorChoice: d.playerColor, emoji: "", participant: .bot(d))
}

@MainActor
struct EscuadronTests {
    @Test func fiveShipsWithThreeExtraBots() {
        let e = EscuadronEngine(players: [guest(1), bot(.hard)], seed: 1)
        #expect(e.ships.count == 5)
        #expect(e.ships.filter { $0.sessionIndex == nil }.allSatisfy { $0.controller == .bot(.hard) })
        #expect(e.ships[0].controller == .human(seat: 0))
    }

    @Test func playerLosesAgainstBotsWhenShotDown() {
        let e = EscuadronEngine(players: [guest(1), bot(.medium)], seed: 2)
        var result: Int?
        e.onFinish = { w, _ in result = w }
        e.skipCountdown()
        e.forceDestroy(0, by: 3)
        for _ in 0..<120 { e.step(dt: 1.0 / 60) }
        #expect(result == 1)
    }

    @Test func lastShipStandingWins() {
        let e = EscuadronEngine(players: [guest(1), bot(.easy)], seed: 3)
        var result: Int?
        e.onFinish = { w, _ in result = w }
        e.skipCountdown()
        for i in 1..<5 { e.forceDestroy(i, by: 0) }
        for _ in 0..<120 { e.step(dt: 1.0 / 60) }
        #expect(result == 0)
        #expect(e.ships[0].kills == 4)
    }

    @Test func twoHumansTheOneWhoLastsLongerWins() {
        let e = EscuadronEngine(players: [guest(1), guest(2)], seed: 4)
        var result: Int?
        e.onFinish = { w, _ in result = w }
        e.skipCountdown()
        e.forceDestroy(1, by: 2)
        e.step(dt: 0.5)
        #expect(result == nil)
        e.forceDestroy(0, by: 3)
        for _ in 0..<120 { e.step(dt: 1.0 / 60) }
        #expect(result == 0)
    }

    @Test func botsFightOnTheirOwn() {
        let e = EscuadronEngine(players: [bot(.hard), bot(.hard)], seed: 5)
        for _ in 0..<(60 * 40) { e.step(dt: 1.0 / 60) }
        #expect(e.aliveCount < 5)
    }

    @Test func worldWrapsAround() {
        let e = EscuadronEngine(players: [guest(1), guest(2)], seed: 6)
        let p = e.wrap(CGPoint(x: -10, y: e.worldSize.height + 5))
        #expect(p.x > 0 && p.y < 10)
        let d = e.delta(from: CGPoint(x: 5, y: 5), to: CGPoint(x: e.worldSize.width - 5, y: 5))
        #expect(abs(d.dx + 10) < 0.001)
    }
}

@MainActor
struct CarritosTests {
    @Test func changingLanesStaysOnTheRoad() {
        let e = CarritosEngine(playerColor: .red, seed: 1)
        for _ in 0..<10 { e.press(.left) }
        #expect(e.targetLane == 0)
        for _ in 0..<10 { e.press(.right) }
        #expect(e.targetLane == CarritosEngine.lanes - 1)
    }

    @Test func hittingACarEndsTheGame() {
        let e = CarritosEngine(playerColor: .red, seed: 2)
        e.placeCar(lane: e.targetLane, z: CarritosEngine.playerZ + 1)
        for _ in 0..<120 { e.update(dt: 1.0 / 60) }
        #expect(e.crashed)
        #expect(e.isOver)
    }

    @Test func dodgingKeepsScoring() {
        let e = CarritosEngine(playerColor: .red, seed: 3)
        for _ in 0..<60 { e.update(dt: 1.0 / 60) }
        #expect(e.score > 0)
        #expect(!e.crashed)
    }

    @Test func everyRowLeavesAFreeLane() {
        let e = CarritosEngine(playerColor: .red, seed: 4)
        // Simula mucho rato sin chocar: mueve el carrito a un carril libre cuando se acerca un coche.
        for _ in 0..<(60 * 120) {
            let soon = e.cars.filter { $0.z > CarritosEngine.playerZ && $0.z < CarritosEngine.playerZ + 30 }
            let blocked = Set(soon.map(\.lane))
            #expect(blocked.count < CarritosEngine.lanes)
            e.update(dt: 1.0 / 60)
            if e.crashed { break }
        }
    }
}

@MainActor
struct ViborasTests {
    @Test func roomFillsWithBotsAndPlayerJoins() {
        let e = ViborasEngine(playerName: "Héctor", playerColor: .green, seed: 1)
        #expect(e.snakes.count == ViborasEngine.botCount)
        #expect(e.phase == .connecting)
        e.join()
        #expect(e.phase == .playing)
        #expect(e.player != nil)
        #expect(e.leaderboard.count == 10)
    }

    @Test func botsLiveFightAndRespawn() {
        let e = ViborasEngine(playerName: "Héctor", playerColor: .green, seed: 2)
        for _ in 0..<(20 * 60) { e.update(dt: 1.0 / 20) }
        // Algunos murieron y entraron otros: siempre hay sala llena (más o menos).
        #expect(e.aliveCount >= ViborasEngine.botCount - 8)
        #expect(e.snakes.allSatisfy { hypot($0.head.x, $0.head.y) <= ViborasEngine.arenaRadius + 40 })
    }

    @Test func playerDiesAtTheBorder() {
        let e = ViborasEngine(playerName: "Héctor", playerColor: .green, seed: 3)
        e.join()
        guard let p = e.player else { Issue.record("sin jugador"); return }
        e.steer = atan2(Double(p.head.y), Double(p.head.x))
        for _ in 0..<(60 * 60) {
            e.update(dt: 1.0 / 30)
            if e.phase == .dead { break }
        }
        #expect(e.phase == .dead)
        #expect(e.finalScore >= 100)
    }
}
