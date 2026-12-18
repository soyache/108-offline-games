import CoreGraphics
import Foundation
import Testing
@testable import Juegos108

struct TenisMesaMarcadorTests {
    @Test func serveChangesEveryTwoPointsAndEveryPointAtDeuce() {
        var m = TenisMesaMarcador(primerSaque: 1)
        #expect(m.saca == 1)
        m.punto(para: 0)
        #expect(m.saca == 1)
        m.punto(para: 0)
        #expect(m.saca == 0)
        // Llevarlo a 6-6.
        for _ in 0..<4 { m.punto(para: 0) }
        for _ in 0..<6 { m.punto(para: 1) }
        #expect(m.puntos == [6, 6])
        #expect(m.enVentaja)
        let s = m.saca
        m.punto(para: 0)
        #expect(m.saca == 1 - s)
        #expect(m.ganador == nil) // 7-6 no alcanza
        m.punto(para: 1)
        #expect(m.saca == s)
        m.punto(para: 0)
        m.punto(para: 0)
        #expect(m.puntos == [9, 7])
        #expect(m.ganador == 0)
        m.punto(para: 1)
        #expect(m.puntos == [9, 7])
    }

    @Test func plainWinAtSeven() {
        var m = TenisMesaMarcador(primerSaque: 0)
        for _ in 0..<7 { m.punto(para: 1) }
        #expect(m.ganador == 1)
    }
}

@MainActor
struct TenisMesaFisicaTests {
    private let size = CGSize(width: 400, height: 800) // L = 800, W = 400; jugador 0 abajo
    private var humans: [Player] { ProfileStore(fileURL: nil).resolve([.guest(1), .guest(2)]) }

    /// Pantalla a partir de coordenadas de mesa (u a lo largo, v a lo ancho).
    private func screen(u: CGFloat, v: CGFloat) -> CGPoint { CGPoint(x: v, y: 800 - u) }

    private func finger(began: CGPoint, at p: CGPoint) -> TouchPoint {
        TouchPoint(id: ObjectIdentifier(NSObject.self), location: p, began: began)
    }

    @MainActor
    private struct Run {
        let engine: TenisMesaEngine
        var now = Date(timeIntervalSince1970: 0)
        mutating func frames(_ n: Int, size: CGSize, each: ((Int) -> Void)? = nil) {
            for k in 0..<n {
                each?(k)
                now += 1.0 / 60
                engine.step(now: now, size: size)
            }
        }
    }

    private func start(_ players: [Player], server: Int = 0) -> Run {
        let engine = TenisMesaEngine(players: players, firstServer: server)
        let run = Run(engine: engine)
        engine.step(now: run.now, size: size)
        return run
    }

    /// Velocidad de salida tras golpear con el dedo moviéndose `du`, `dv` puntos por cuadro.
    private func hit(du: CGFloat, dv: CGFloat) -> CGVector {
        var run = start(humans)
        let e = run.engine
        let began = screen(u: 30, v: 200)
        e.touches = [finger(began: began, at: began)]
        run.frames(2, size: size)
        e.ponerPelota(CGPoint(x: 180, y: 200), vel: CGVector(dx: -400, dy: 0))
        var u: CGFloat = 30, v: CGFloat = 200
        var out = CGVector.zero
        run.frames(40, size: size) { _ in
            if e.vel.dx > 0 { return }
            u += du; v += dv
            e.touches = [self.finger(began: began, at: self.screen(u: u, v: v))]
        }
        out = e.vel
        return out
    }

    @Test func stillPaddleSendsTheBallBack() {
        let out = hit(du: 0, dv: 0)
        #expect(out.dx >= 800 * 0.42 - 1)
    }

    @Test func pushingForwardHitsHarder() {
        let still = hit(du: 0, dv: 0)
        let pushed = hit(du: 22, dv: 0)
        #expect(pushed.dx > still.dx * 1.4)
    }

    @Test func sweepingSidewaysCarriesAndCurvesTheBall() {
        var run = start(humans)
        let e = run.engine
        let began = screen(u: 30, v: 150)
        e.touches = [finger(began: began, at: began)]
        run.frames(2, size: size)
        e.ponerPelota(CGPoint(x: 160, y: 255), vel: CGVector(dx: -400, dy: 0))
        var u: CGFloat = 30, v: CGFloat = 150
        for _ in 0..<30 where e.vel.dx <= 0 {
            u += 4; v += 16
            e.touches = [finger(began: began, at: screen(u: u, v: v))]
            run.frames(1, size: size)
        }
        #expect(e.vel.dx > 0)
        #expect(e.vel.dy > 20, "\(e.vel) \(e.spin) \(e.paddle) \(e.ball)") // la arrastró hacia donde barrió
        #expect(e.spin < 0)    // con efecto
        let lateral = e.vel.dy / e.vel.dx
        e.touches = []
        run.frames(8, size: size)
        #expect(e.vel.dy / e.vel.dx < lateral) // y se curva de regreso
    }

    @Test func pushingTheBallServes() {
        var run = start(humans, server: 0)
        let e = run.engine
        #expect(e.fase == .saque)
        let began = screen(u: 30, v: 200)
        e.touches = [finger(began: began, at: began)]
        var u: CGFloat = 30
        run.frames(18, size: size) { _ in
            u += 14
            e.touches = [self.finger(began: began, at: self.screen(u: u, v: 200))]
        }
        #expect(e.fase == .juego)
        #expect(e.vel.dx > 0)
    }

    @Test func receiverCannotTouchTheServe() {
        var run = start(humans, server: 1)
        let e = run.engine
        // El jugador 0 empuja con todo hacia la red: la pelota del saque está del otro lado y no se mueve.
        let began = screen(u: 30, v: 200)
        var u: CGFloat = 30
        run.frames(30, size: size) { _ in
            u += 20
            e.touches = [self.finger(began: began, at: self.screen(u: u, v: 200))]
        }
        #expect(e.fase == .saque)
        #expect(e.vel == .zero)
    }

    @Test func fingerCrossingTheNetKeepsItsPaddle() {
        var run = start(humans)
        let e = run.engine
        let rival = e.paddle[1]
        e.touches = [finger(began: screen(u: 100, v: 200), at: screen(u: 700, v: 120))]
        run.frames(30, size: size)
        #expect(e.paddle[1] == rival)
        #expect(e.paddle[0].x < 400)
        #expect(abs(e.paddle[0].y - 120) < 2)
    }

    @Test func missingTheBallGivesThePointToTheRival() {
        var run = start(humans)
        let e = run.engine
        // La raqueta 0 se va a un costado y la pelota pasa por el otro.
        e.touches = [finger(began: screen(u: 30, v: 30), at: screen(u: 30, v: 30))]
        e.ponerPelota(CGPoint(x: 300, y: 330), vel: CGVector(dx: -900, dy: 0))
        run.frames(40, size: size)
        #expect(e.marcador.puntos == [0, 1])
    }

    @Test(arguments: [CGSize(width: 400, height: 800), CGSize(width: 390, height: 600), CGSize(width: 800, height: 400)])
    func botServesRightAway(size: CGSize) {
        for d in [BotDifficulty.easy, .medium, .hard] {
            let players = ProfileStore(fileURL: nil).resolve([.guest(1), .bot(d)])
            let e = TenisMesaEngine(players: players, firstServer: 1)
            var now = Date(timeIntervalSince1970: 0)
            e.step(now: now, size: size)
            var frames = 0
            while e.fase == .saque && frames < 600 {
                now += 1.0 / 60
                e.step(now: now, size: size)
                frames += 1
            }
            // Saca en poco más de un segundo, no al saque automático de los 6 s.
            #expect(frames < 90, "\(d) \(size): \(frames) cuadros")
            #expect(e.vel.dx < 0) // hacia el jugador 0
        }
    }

    @Test func hardBotBeatsEasyBot() {
        let players = ProfileStore(fileURL: nil).resolve([.bot(.hard), .bot(.easy)])
        var run = start(players)
        var longest = 0
        for _ in 0..<(60 * 60 * 15) where !run.engine.isOver {
            run.frames(1, size: size)
            longest = max(longest, run.engine.rallyHits)
        }
        #expect(run.engine.isOver)
        #expect(run.engine.marcador.ganador == 0)
        #expect(longest >= 3) // hay peloteo, no puntos regalados
    }

    @Test func hardBotsRally() {
        let players = ProfileStore(fileURL: nil).resolve([.bot(.hard), .bot(.hard)])
        var run = start(players)
        var longest = 0
        for _ in 0..<(60 * 90) where !run.engine.isOver {
            run.frames(1, size: size)
            longest = max(longest, run.engine.rallyHits)
        }
        #expect(longest >= 6)
    }
}
