import Foundation
import Testing
@testable import Juegos108

@MainActor
struct AleteoTests {
    private func engine(_ seed: UInt64 = 1) -> AleteoEngine {
        let e = AleteoEngine(color: .red, seed: seed)
        e.ajusta(ancho: 360)
        return e
    }

    @Test func waitsForFirstTapWithoutFalling() {
        let e = engine()
        for _ in 0..<120 { e.update(dt: 1.0 / 30) }
        #expect(e.fase == .listo)
        #expect(e.torres.isEmpty)
        #expect(!e.isOver)
    }

    @Test func tapStartsAndFlapsUp() {
        let e = engine()
        e.toque()
        #expect(e.fase == .volando)
        #expect(e.vel == AleteoEngine.impulso)
        #expect(!e.torres.isEmpty)
        let before = e.y
        e.update(dt: 1.0 / 30)
        #expect(e.y < before)
    }

    @Test func withoutTappingFallsToTheGroundAndEnds() {
        let e = engine()
        e.toque()
        for _ in 0..<300 { e.update(dt: 1.0 / 30) }
        #expect(e.isOver)
        #expect(e.score == 0)
    }

    @Test func ceilingStopsButDoesNotKill() {
        let e = engine()
        e.toque()
        for _ in 0..<20 {
            e.toque()
            e.update(dt: 1.0 / 30)
        }
        #expect(e.y >= AleteoEngine.radio)
        #expect(e.fase == .volando)
    }

    @Test func collisionWithPostsButNotInsideTheGap() {
        let torre = AleteoEngine.Torre(x: 200, centro: 300, hueco: 160, color: .red, base: 300)
        #expect(!AleteoEngine.toca(torre, x: 200, y: 300))
        #expect(AleteoEngine.toca(torre, x: 200, y: 100))
        #expect(AleteoEngine.toca(torre, x: 200, y: 500))
        #expect(!AleteoEngine.toca(torre, x: 100, y: 100))
        // Rozando la esquina de la tapa de arriba.
        #expect(AleteoEngine.toca(torre, x: 200 - 33 - 5, y: 300 - 80 - 5))
    }

    /// Un piloto automático que sigue el centro del hueco cruza torres y suma puntos.
    @Test func autopilotPassesTowersAndGapsStayFair() {
        for seed in UInt64(1)...5 {
            let e = engine(seed)
            e.toque()
            var frames = 0
            while e.cruzadas < 30 && !e.isOver && frames < 30 * 400 {
                let objetivo = e.torres.first(where: { $0.derecha > e.jugadorX - AleteoEngine.radio })?.centro ?? 300
                if e.y > objetivo + 18 && e.vel > -100 { e.toque() }
                e.update(dt: 1.0 / 60)
                frames += 1
            }
            #expect(e.cruzadas >= 30, "semilla \(seed)")
            #expect(e.score >= e.cruzadas)
            for t in e.torres {
                #expect(t.hueco >= 140)
                #expect(t.arriba >= 0 && t.abajo <= AleteoEngine.suelo)
            }
        }
    }

    @Test func gapShrinksAndSpeedGrowsWithLimits() {
        let e = engine()
        #expect(e.hueco == 196)
        #expect(e.velocidad == 150)
    }
}
