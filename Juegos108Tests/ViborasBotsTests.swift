import Foundation
import Testing
@testable import Juegos108

@MainActor
struct ViborasBotsTests {
    /// Los bots pueden dar una vuelta, pero no quedarse en eso: antes pasaban así el 70 % del tiempo.
    @Test(arguments: [1, 2] as [UInt64])
    func losBotsNoSeQuedanDandoVueltas(seed: UInt64) {
        let engine = ViborasEngine(playerName: "Yo", playerColor: .red, seed: seed)
        let dt = 1.0 / 30, ventana = Int(6 / dt)
        var angulo: [Int: Double] = [:], giros: [Int: [Double]] = [:]
        var total = 0.0, girando = 0.0
        for _ in 0..<Int(45 / dt) {
            engine.update(dt: dt)
            for s in engine.snakes where s.alive {
                giros[s.id, default: []].append(s.angle - (angulo[s.id] ?? s.angle))
                angulo[s.id] = s.angle
                guard giros[s.id]!.count >= ventana else { continue }
                if giros[s.id]!.count > ventana { giros[s.id]!.removeFirst() }
                total += dt
                // Una vuelta completa hacia el mismo lado en los últimos 6 segundos.
                if abs(giros[s.id]!.reduce(0, +)) >= 2 * .pi { girando += dt }
            }
        }
        #expect(total > 0)
        #expect(girando / total < 0.12)
        // Y siguen comiendo: alguna ya es bien grande.
        #expect(engine.snakes.contains { $0.mass > 150 })
    }
}
