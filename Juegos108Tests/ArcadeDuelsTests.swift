import CoreGraphics
import Foundation
import Testing
@testable import Juegos108

/// Generador con semilla para pruebas repetibles.
struct ArcadeDuelsSeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

struct RPSTests {
    @Test func rulesAndMatch() {
        #expect(RPSHand.rock.beats(.scissors))
        #expect(RPSHand.paper.beats(.rock))
        #expect(RPSHand.scissors.beats(.paper))
        #expect(RPSHand.winner(.rock, .rock) == nil)
        #expect(RPSHand.winner(.rock, .paper) == 1)

        var m = RPSMatch()
        m.play(.rock, .scissors)
        m.play(.rock, .rock)
        m.play(.paper, .rock)
        #expect(m.winner == nil)
        m.play(.scissors, .paper)
        #expect(m.winner == 0)
        #expect(m.wins == [3, 0])
        #expect(m.rounds.count == 4)
    }

    @Test func hardBotPunishesARepetitivePlayer() {
        var rng = ArcadeDuelsSeededRNG(state: 7)
        var match = RPSMatch(target: 100)
        for _ in 0..<40 {
            let bot = RPSAI.choose(difficulty: .hard, opponentHistory: match.hands(of: 0), myHistory: match.hands(of: 1), using: &rng)
            match.play(.rock, bot)
        }
        #expect(match.wins[1] > 25)
    }
}

struct PenaltiesTests {
    @Test func shootoutEndsEarlyWhenDecided() {
        var s = PenaltyShootout(firstKicker: 0)
        // 0 mete 3, 1 falla 3: 3 > 0 + 2 restantes.
        for _ in 0..<3 {
            s.record(goal: true)
            s.record(goal: false)
        }
        #expect(s.winner == 0)
    }

    @Test func suddenDeath() {
        var s = PenaltyShootout(firstKicker: 1)
        for _ in 0..<10 { s.record(goal: true) }
        #expect(s.winner == nil)
        #expect(s.isSuddenDeath)
        #expect(s.kicker == 1)
        s.record(goal: true)   // jugador 1 mete
        #expect(s.winner == nil)
        s.record(goal: false)  // jugador 0 falla
        #expect(s.winner == 1)
    }

    @Test func keeperOnTheRightSpotSavesMost() {
        var rng = ArcadeDuelsSeededRNG(state: 3)
        let shot = PenaltyZone(column: 0, row: 1)
        var saved = 0, goals = 0
        for _ in 0..<500 {
            switch PenaltyRules.resolve(shot: shot, dive: shot, using: &rng) {
            case .saved: saved += 1
            case .goal: goals += 1
            case .missed: break
            }
        }
        #expect(saved > goals * 3)
        var wrongSideGoals = 0
        for _ in 0..<200 where PenaltyRules.resolve(shot: shot, dive: PenaltyZone(column: 2, row: 1), using: &rng) == .goal {
            wrongSideGoals += 1
        }
        #expect(wrongSideGoals > 170)
    }
}

struct TanksTests {
    private func flatWorld() -> TanksWorld {
        TanksWorld(heights: Array(repeating: 100, count: TanksWorld.columns + 1), tankX: [150, 850])
    }

    @Test func shotLandsAndCarvesACrater() {
        var world = flatWorld()
        let shot = TanksPhysics.simulate(world: world, shooter: 0, angle: 45, power: 40)
        guard case .ground(let p) = shot.impact else {
            Issue.record("Debía caer en el suelo: \(shot.impact)")
            return
        }
        #expect(p.x > 150)
        let before = world.groundHeight(at: p.x)
        _ = TanksPhysics.apply(shot, to: &world)
        #expect(world.groundHeight(at: p.x) < before)
    }

    @Test func hardBotHitsOnFlatGround() {
        var world = flatWorld()
        world.wind = 20
        let aim = TanksAI.bestAim(world: world, shooter: 0)
        let shot = TanksPhysics.simulate(world: world, shooter: 0, angle: aim.angle, power: aim.power)
        let damage = TanksPhysics.damage(world: world, shot: shot)
        #expect(damage[1] >= 20)
        #expect(damage[0] == 0)
    }

    @Test func randomWorldIsPlayable() {
        var rng = ArcadeDuelsSeededRNG(state: 11)
        for _ in 0..<10 {
            let world = TanksWorld.random(using: &rng)
            #expect(world.heights.count == TanksWorld.columns + 1)
            #expect(world.tankX[0] < world.tankX[1])
            #expect(world.heights.allSatisfy { $0 > 0 && $0 < TanksWorld.height })
        }
    }
}

struct LightCyclesTests {
    @Test func crashIntoWallLosesTheRound() {
        var b = LightCyclesBoard(length: 20, width: 10)
        b.turn(0, to: .left)   // jugador 0 va hacia el borde
        b.turn(1, to: .right)
        for _ in 0..<6 { b.advance() }
        #expect(b.isRoundOver)
        #expect(b.crashed[0])
    }

    @Test func cannotReverse() {
        var b = LightCyclesBoard(length: 20, width: 10)
        b.turn(0, to: .down)
        #expect(b.dirs[0] == .up)
    }

    @Test func botsSurviveAWhile() {
        var rng = ArcadeDuelsSeededRNG(state: 5)
        var b = LightCyclesBoard(length: 40, width: 24)
        var steps = 0
        while !b.isRoundOver && steps < 2000 {
            b.turn(0, to: LightCyclesAI.choose(board: b, me: 0, difficulty: .hard, using: &rng))
            b.turn(1, to: LightCyclesAI.choose(board: b, me: 1, difficulty: .medium, using: &rng))
            b.advance()
            steps += 1
        }
        #expect(steps > 60)
    }
}
