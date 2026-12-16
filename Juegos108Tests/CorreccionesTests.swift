import CoreGraphics
import Foundation
import Testing
@testable import Juegos108

/// Errores de la revisión de diciembre de 2026, para que no vuelvan.
@MainActor
private func duel(_ store: ProfileStore? = nil, bot: BotDifficulty? = nil) -> GameSession {
    let helper = ProfileStore(fileURL: nil)
    let rival: Participant = bot.map { .bot($0) } ?? .guest(2)
    return GameSession(definition: ConnectFourModule.definition, players: helper.resolve([.guest(1), rival]), store: store)
}

@MainActor
struct SessionPauseTests {
    @Test func nothingIsSavedAfterLeaving() {
        let store = ProfileStore(fileURL: nil)
        let session = duel(store)
        session.abandon()
        session.finish(winner: 0)
        session.finishDraw()
        session.finishSolo(score: 10)
        #expect(store.history.isEmpty)
        #expect(session.outcome == nil)
    }

    @Test func waitStopsWhilePausedAndEndsWhenLeaving() async {
        let session = duel()
        session.setPaused(true)
        var result: Bool?
        let task = Task { result = await session.wait(.milliseconds(10)) }
        try? await Task.sleep(for: .milliseconds(300))
        #expect(result == nil)
        session.setPaused(false)
        await task.value
        #expect(result == true)

        session.abandon()
        #expect(await session.wait(.milliseconds(10)) == false)
    }

    @Test func botDoesNotPlayWhilePaused() async {
        let session = duel(bot: .easy)
        let game = ConnectFourGame(session: session)
        game.tap(column: 3)
        session.setPaused(true)
        try? await Task.sleep(for: .milliseconds(1300))
        #expect(game.moveCount == 1)
        session.setPaused(false)
        for _ in 0..<60 where game.moveCount == 1 { try? await Task.sleep(for: .milliseconds(50)) }
        #expect(game.moveCount == 2)
    }

    @Test func clocksSkipPauses() {
        let session = duel()
        let t0 = Date(timeIntervalSince1970: 1000)
        session.setPaused(true, at: t0.addingTimeInterval(10))
        #expect(session.activeTime(from: t0, to: t0.addingTimeInterval(30)) == 10)
        session.setPaused(false, at: t0.addingTimeInterval(40))
        #expect(session.activeTime(from: t0, to: t0.addingTimeInterval(45)) == 15)
        // Una pausa anterior al inicio no descuenta nada.
        #expect(session.activeTime(from: t0.addingTimeInterval(50), to: t0.addingTimeInterval(60)) == 10)
    }

    @Test func exitButtonAvoidsTheFold() {
        let tall = CGSize(width: 600, height: 800), wide = CGSize(width: 800, height: 600)
        #expect(GameHostView.closeButtonPosition(.midline, in: tall, fold: nil).y == 400)
        let laptop = CGRect(x: 0, y: 390, width: 600, height: 20)
        #expect(GameHostView.closeButtonPosition(.midline, in: tall, fold: laptop).y - 22 >= laptop.maxY)
        let book = CGRect(x: 390, y: 0, width: 20, height: 600)
        #expect(GameHostView.closeButtonPosition(.midline, in: wide, fold: book).x - 22 >= book.maxX)
    }
}

@MainActor
struct MatchSetupTests {
    @Test func rivalsNeverShareColor() {
        let store = ProfileStore(fileURL: nil)
        for color in PlayerColor.allCases {
            let a = store.addProfile(name: "A", color: color), b = store.addProfile(name: "B", color: color)
            let rivals: [Participant] = [.profile(b.id), .bot(.easy), .bot(.medium), .bot(.hard), .guest(2)]
            for rival in rivals {
                let players = store.resolve([.profile(a.id), rival])
                #expect(players[0].colorChoice == color)
                #expect(players[1].colorChoice != color)
            }
            let first = store.resolve([.guest(1), .profile(a.id)])
            #expect(first[0].colorChoice != first[1].colorChoice && first[1].colorChoice == color)
        }
    }

    @Test func suggestedColorsAvoidBots() {
        let store = ProfileStore(fileURL: nil)
        let bots = BotDifficulty.allCases.map(\.playerColor)
        for _ in 0..<4 {
            let color = store.suggestedColor()
            #expect(!bots.contains(color))
            store.addProfile(name: "X", color: color)
        }
    }

    @Test func deletingAProfileLeavesAValidSetup() {
        let store = ProfileStore(fileURL: nil)
        let definition = ConnectFourModule.definition
        let a = store.addProfile(name: "A", color: .azul), b = store.addProfile(name: "B", color: .verde)

        store.rememberParticipants([.profile(a.id), .bot(.hard)], for: "x")
        store.deleteProfile(a.id)
        #expect(store.defaultParticipants(for: definition, last: store.lastParticipants["x"]!) == [.profile(b.id), .bot(.hard)])

        // Con la pantalla abierta, el cuadro todavía apunta al perfil borrado.
        #expect(store.defaultParticipants(for: definition, last: [.profile(a.id), .profile(b.id)]) == [.guest(1), .profile(b.id)])
        // El invitado que quedó solo no se repite.
        store.deleteProfile(b.id)
        let guests = store.defaultParticipants(for: definition, last: [.guest(2)])
        #expect(Set(guests).count == 2)
    }
}

@MainActor
struct RealTimeFixesTests {
    private let size = CGSize(width: 400, height: 800)
    private var humans: [Player] { ProfileStore(fileURL: nil).resolve([.guest(1), .guest(2)]) }

    private func finger(from began: CGPoint, to location: CGPoint) -> TouchPoint {
        TouchPoint(id: ObjectIdentifier(NSObject.self), location: location, began: began)
    }

    @Test func lightCyclesDoNotCatchUpAfterPause() throws {
        let game = LightCyclesGame(players: humans)
        var now = Date(timeIntervalSince1970: 0)
        func run(_ frames: Int) { for _ in 0..<frames { now += 1.0 / 60; game.step(now: now, size: size) } }
        run(170)
        let before = try #require(game.board).heads[0]
        now += 20
        run(10)
        let after = try #require(game.board).heads[0]
        #expect(abs(after.u - before.u) + abs(after.v - before.v) <= 3)
    }

    @Test func fingerCrossingTheNetKeepsItsPaddle() {
        let engine = PongEngine(players: humans, firstServeToward: 0)
        var now = Date(timeIntervalSince1970: 0)
        engine.step(now: now, size: size)
        // Empieza abajo (jugador 1) y termina arriba, del lado del rival.
        engine.touches = [finger(from: CGPoint(x: 200, y: 700), to: CGPoint(x: 100, y: 200))]
        for _ in 0..<30 { now += 1.0 / 60; engine.step(now: now, size: size) }
        #expect(abs(engine.paddle[0] - 100) < 5)
        #expect(engine.paddle[1] == 200)
    }

    @Test func fingerCrossingTheCenterKeepsItsMallet() {
        let engine = AirHockeyEngine(players: humans, firstServeTo: 0)
        var now = Date(timeIntervalSince1970: 0)
        engine.step(now: now, size: size)
        let rival = engine.mallet[1]
        engine.touches = [finger(from: CGPoint(x: 200, y: 700), to: CGPoint(x: 100, y: 200))]
        for _ in 0..<30 { now += 1.0 / 60; engine.step(now: now, size: size) }
        #expect(engine.mallet[1] == rival)
        #expect(abs(engine.mallet[0].y - 100) < 5)
    }

    @Test func slowMotionEnds() {
        let engine = LadrillosEngine(seed: 1)
        let brick = LadrillosBrick(rect: CGRect(x: 2, y: 2, width: 4, height: 4), hits: 9, maxHits: 9, color: .red, points: 1)
        func speed() -> CGFloat { engine.balls.first.map { hypot($0.velocity.dx, $0.velocity.dy) } ?? 0 }
        func run(_ seconds: Double) {
            for _ in 0..<Int(seconds * 60) {
                // Recolocar la bola en el centro para que no se pierda.
                let v = engine.balls.first?.velocity ?? .zero
                engine.load(bricks: [brick], ball: LadrillosBall(position: CGPoint(x: LadrillosEngine.width / 2, y: 250), velocity: v))
                engine.update(dt: 1.0 / 60)
            }
        }
        engine.load(bricks: [brick], ball: LadrillosBall(position: CGPoint(x: 180, y: 250), velocity: CGVector(dx: 0, dy: -300)))
        engine.apply(.slow)
        run(5)
        #expect(speed() < 220)
        run(8)
        #expect(speed() > 295)
    }
}

@MainActor
struct TurnFixesTests {
    @Test func dartsBotNeverAimsToBust() {
        for difficulty in BotDifficulty.allCases {
            for remaining in 1...301 {
                let hit = DartsBoard.score(at: DartsAI.target(remaining: remaining, difficulty: difficulty))
                #expect(hit.points <= remaining, "\(difficulty) con \(remaining) apunta a \(hit.label)")
            }
        }
    }

    @Test func memoryKeepsColumnsAfterFirstCard() {
        let game = MemoryMatchGame(session: duel())
        game.choose(.easy)
        game.tap(0, columns: 3)
        game.tap(1, columns: 4)
        #expect(game.columns == 3)
        game.choose(.easy)
        #expect(game.columns == nil)
    }
}
