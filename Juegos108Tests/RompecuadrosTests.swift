import Foundation
import Testing
@testable import Juegos108

@MainActor
struct RompecuadrosTests {
    @Test func everyPaintingFillsTheWall() {
        #expect(RompecuadrosCuadro.todos.count >= 6)
        for cuadro in RompecuadrosCuadro.todos {
            #expect(cuadro.filas.count == RompecuadrosEngine.rows)
            #expect(cuadro.filas.allSatisfy { $0.count == RompecuadrosEngine.columns })
            let celdas = cuadro.celdas
            #expect(celdas.allSatisfy { $0 >= 0 && Int($0) < cuadro.paleta.count })
            // Que de verdad sea un dibujo y no un solo color.
            #expect(Set(celdas).count >= 6)
        }
        #expect(Set(RompecuadrosCuadro.todos.map(\.id)).count == RompecuadrosCuadro.todos.count)
    }

    @Test func spriteIs32x32() {
        let sprite = RompecuadrosModule.definition.sprite ?? []
        #expect(sprite.count == 32)
        #expect(sprite.allSatisfy { $0.count == 32 })
    }

    @Test func ballBreaksBrickAndBounces() {
        let engine = RompecuadrosEngine(seed: 1)
        let ball = RompecuadrosBall(position: CGPoint(x: 185, y: 300), velocity: CGVector(dx: 0, dy: -330))
        engine.cargarPrueba(ladrillos: [(18, 10), (0, 0)], bolas: [ball])
        for _ in 0..<40 { engine.update(dt: 1.0 / 60.0) }
        #expect(!engine.ladrilloEn(columna: 18, fila: 10))
        #expect(engine.ladrilloEn(columna: 0, fila: 0))
        #expect(engine.score > 0)
        #expect((engine.balls.first?.velocity.dy ?? 0) > 0)
    }

    @Test func multiplyingStacksAndRespectsTheCap() {
        let engine = RompecuadrosEngine(seed: 2)
        let ball = RompecuadrosBall(position: CGPoint(x: 180, y: 540), velocity: CGVector(dx: 0, dy: -330))
        engine.cargarPrueba(ladrillos: [(0, 0)], bolas: [ball])
        engine.multiply(by: 3)
        #expect(engine.balls.count == 3)
        engine.multiply(by: 2)
        #expect(engine.balls.count == 6)
        engine.multiply(by: 5)
        #expect(engine.balls.count == 30)
        for _ in 0..<6 { engine.multiply(by: 5) }
        #expect(engine.balls.count == RompecuadrosEngine.maxBalls)
        // Todas salen en direcciones distintas, no encimadas.
        let directions = Set(engine.balls.prefix(5).map { Int(atan2($0.velocity.dy, $0.velocity.dx) * 100) })
        #expect(directions.count == 5)
    }

    @Test func lastBricksCollapseAndNextPaintingStarts() {
        let engine = RompecuadrosEngine(seed: 3)
        let first = engine.cuadro.id
        // Quedan 30 de un cuadro de 1584: al romper uno, el resto se derrumba solo.
        let wall = (0..<30).map { ($0, 20) }
        let ball = RompecuadrosBall(position: CGPoint(x: 5, y: 300), velocity: CGVector(dx: 0, dy: -330))
        engine.cargarPrueba(ladrillos: wall, bolas: [ball], total: RompecuadrosEngine.columns * RompecuadrosEngine.rows)
        for _ in 0..<600 where engine.level == 1 { engine.update(dt: 1.0 / 60.0) }
        #expect(engine.level == 2)
        #expect(engine.cuadro.id != first)
        #expect(engine.bricksLeft == engine.bricksTotal)
        #expect(engine.ballOnPaddle)
    }

    @Test func losingEveryBallCostsALife() {
        let engine = RompecuadrosEngine(seed: 4)
        let falling = (0..<3).map { RompecuadrosBall(position: CGPoint(x: 20 + CGFloat($0) * 10, y: 620), velocity: CGVector(dx: 0, dy: 330)) }
        engine.cargarPrueba(ladrillos: [(0, 0)], bolas: falling)
        for _ in 0..<30 { engine.update(dt: 1.0 / 60.0) }
        #expect(engine.lives == RompecuadrosEngine.startLives - 1)
        #expect(engine.ballOnPaddle)
        #expect(!engine.isOver)
    }

    @Test func powerBrickMultipliesInstantly() {
        let engine = RompecuadrosEngine(seed: 5)
        let ball = RompecuadrosBall(position: CGPoint(x: 185, y: 300), velocity: CGVector(dx: 0, dy: -330))
        engine.cargarPrueba(ladrillos: [(18, 10), (0, 0)], bolas: [ball], poder: .x5)
        for _ in 0..<40 where engine.ladrilloEn(columna: 18, fila: 10) { engine.update(dt: 1.0 / 60.0) }
        #expect(!engine.ladrilloEn(columna: 18, fila: 10))
        // Sin atrapar nada: la bola ya son cinco.
        #expect(engine.balls.count == 5)
        #expect(!engine.popups.isEmpty)
    }

    @Test func losingTheLastBallTakesPowersButKeepsThePainting() {
        let engine = RompecuadrosEngine(seed: 6)
        let ball = RompecuadrosBall(position: CGPoint(x: 185, y: 300), velocity: CGVector(dx: 0, dy: -330))
        engine.cargarPrueba(ladrillos: [(18, 10), (0, 0), (5, 5)], bolas: [ball], poder: .fuego)
        for _ in 0..<40 where engine.ladrilloEn(columna: 18, fila: 10) { engine.update(dt: 1.0 / 60.0) }
        #expect(engine.onFire)
        // La bola cae sin que la paleta la alcance.
        let falling = RompecuadrosBall(position: CGPoint(x: 10, y: 620), velocity: CGVector(dx: 0, dy: 330))
        engine.cargarPrueba(ladrillos: [(0, 0), (5, 5)], bolas: [falling])
        for _ in 0..<30 { engine.update(dt: 1.0 / 60.0) }
        #expect(engine.lives == RompecuadrosEngine.startLives - 1)
        #expect(!engine.onFire)
        #expect(engine.ladrilloEn(columna: 0, fila: 0))
        #expect(engine.ladrilloEn(columna: 5, fila: 5))
        #expect(engine.level == 1)
    }
}
