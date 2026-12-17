import Foundation
import Testing
@testable import Juegos108

@MainActor
struct SaltoPixelTests {
    private func engine(_ seed: UInt64 = 1) -> SaltoPixelEngine {
        SaltoPixelEngine(playerColor: .red, seed: seed)
    }

    @Test func startsStandingOnFirstPlatformWithNextOneReady() {
        let e = engine()
        #expect(e.phase == .idle)
        #expect(e.platforms.count == 2)
        #expect(e.current.contains(x: e.playerX, z: e.playerZ))
        #expect(e.next != nil)
    }

    @Test func perfectJumpsBuildCombo() {
        let e = engine(2)
        e.jump(distance: e.distanceToNextCenter)
        e.finishJump()
        #expect(e.phase == .idle)
        #expect(e.combo == 1)
        let afterFirst = e.score
        #expect(afterFirst >= 2)
        e.jump(distance: e.distanceToNextCenter)
        e.finishJump()
        #expect(e.combo == 2)
        #expect(e.jumps == 2)
        #expect(e.score >= afterFirst + 4)
    }

    @Test func offCenterLandingGivesOnePointAndResetsCombo() {
        let e = engine(3)
        e.jump(distance: e.distanceToNextCenter)
        e.finishJump()
        #expect(e.combo == 1)
        let before = e.score
        let bonus = e.next?.bonus == true ? SaltoPixelEngine.bonusPoints : 0
        let half = e.next!.half
        // Cae dentro, pero lejos del centro.
        e.jump(distance: e.distanceToNextCenter - half * 0.8)
        e.finishJump()
        #expect(e.phase == .idle)
        #expect(e.combo == 0)
        #expect(e.score == before + 1 + bonus)
    }

    @Test func overshootingFallsAndEndsTheGame() {
        let e = engine(4)
        e.jump(distance: e.distanceToNextCenter + e.next!.half + 1.5)
        e.finishJump()
        #expect(e.isOver)
        #expect(e.score == 0)
    }

    @Test func tinyHopStaysOnTheSamePlatform() {
        let e = engine(5)
        e.jump(distance: 0.1)
        e.finishJump()
        #expect(e.phase == .idle)
        #expect(!e.isOver)
        #expect(e.jumps == 0)
    }

    @Test func holdingChargesAndReleasingJumps() {
        let e = engine(6)
        e.press(.action)
        #expect(e.phase == .charging)
        for _ in 0..<15 { e.update(dt: 1.0 / 30) }
        #expect(e.charge > 2.5 && e.charge < 3.5)
        e.release(.action)
        #expect(e.phase == .jumping)
    }

    @Test func chargeStopsAtTheMaximum() {
        let e = engine(7)
        e.fieldAim(x: 0.5, touching: true)
        for _ in 0..<200 { e.update(dt: 1.0 / 30) }
        #expect(e.charge == SaltoPixelEngine.maxJump)
        e.fieldAim(x: 0.5, touching: false)
        #expect(e.phase == .jumping)
    }

    @Test func everyGeneratedPlatformIsReachable() {
        for seed in UInt64(1)...20 {
            let e = engine(seed)
            for _ in 0..<60 {
                #expect(e.distanceToNextCenter < SaltoPixelEngine.maxJump)
                // Las plataformas nunca se enciman.
                let gap = e.distanceToNextCenter - e.current.half - e.next!.half
                #expect(gap > 0.3)
                e.jump(distance: e.distanceToNextCenter)
                e.finishJump()
                #expect(!e.isOver)
            }
            #expect(e.jumps == 60)
            #expect(e.platforms.count <= 6)
        }
    }

    @Test func isRegisteredAsSoloGame() {
        let def = GameRegistry.definition(id: "saltopixel")
        #expect(def?.mode == .solo)
        #expect(def?.sprite?.count == 32)
        #expect(def?.sprite?.allSatisfy { $0.count == 32 } == true)
    }
}
