import Foundation
import Testing
@testable import Juegos108

/// Casos corregidos en el pulido juego por juego.
@MainActor
struct PulidoArcadeTests {
    @Test func spinningOnTheFloorCannotDelayThePieceForever() {
        let engine = BloquesEngine(seed: 4)
        let empty: [[BloquesKind?]] = Array(repeating: Array(repeating: nil, count: BloquesEngine.columns), count: BloquesEngine.rows)
        engine.load(board: empty, current: BloquesPiece(kind: .t, x: 4, y: BloquesEngine.rows - 3))
        for _ in 0..<(60 * 20) where engine.board.joined().allSatisfy({ $0 == nil }) {
            engine.rotate(1)
            engine.update(dt: 1.0 / 60.0)
        }
        #expect(engine.board.joined().contains { $0 != nil })
    }

    @Test func snakeWaitsForTheFirstMove() {
        let engine = SerpienteEngine(seed: 5)
        let start = engine.body
        for _ in 0..<300 { engine.update(dt: 1.0 / 30.0) }
        #expect(engine.body == start && !engine.isOver)
        engine.press(.right)
        for _ in 0..<10 { engine.update(dt: 1.0 / 30.0) }
        #expect(engine.body != start)
    }

    @Test func lastDotWinsEvenWithAGhostOnTop() {
        let engine = LaberintoEngine(seed: 6)
        engine.loadLastDot()
        engine.update(dt: 1.0 / 60.0)
        #expect(engine.levelClearAt != nil)
        #expect(engine.dyingSince == nil)
    }
}

@MainActor
struct PulidoNucleoTests {
    @Test func eachDifficultyKeepsItsOwnRecord() {
        let store = ProfileStore(fileURL: nil)
        let profile = store.addProfile(name: "Ana", color: .azul, emoji: "🙂")
        let player = store.resolve(.profile(profile.id))
        #expect(store.recordSolo(gameID: "sudoku", player: player, score: 300, level: "easy"))
        #expect(store.recordSolo(gameID: "sudoku", player: player, score: 200, level: "hard"))
        #expect(!store.recordSolo(gameID: "sudoku", player: player, score: 250, level: "easy"))
        let stats = store.profile(profile.id)?.stats(for: "sudoku")
        #expect(stats?.best(level: "easy") == 300 && stats?.best(level: "hard") == 200 && stats?.bestScore == 300)
    }

    @Test func zeroPointsIsNeverARecord() {
        let store = ProfileStore(fileURL: nil)
        let player = store.resolve(.guest(1))
        #expect(!store.recordSolo(gameID: "bloques", player: player, score: 0))
    }

    @Test func oneDamagedProfileDoesNotEraseTheOthers() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "datos.json")
        do {
            let store = ProfileStore(fileURL: url)
            _ = store.addProfile(name: "Ana", color: .azul, emoji: "🙂")
            _ = store.addProfile(name: "Beto", color: .rojo, emoji: "😎")
        }
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var profiles = try #require(json["profiles"] as? [[String: Any]])
        profiles[0]["id"] = 7
        json["profiles"] = profiles
        try JSONSerialization.data(withJSONObject: json).write(to: url)

        let reloaded = ProfileStore(fileURL: url)
        #expect(reloaded.profiles.count == 1)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(files.contains { $0.contains("corrupt") })
    }
}

@MainActor
struct PulidoDuelosTests {
    private var players: [Player] { ProfileStore(fileURL: nil).resolve([.guest(1), .guest(2)]) }

    @Test func fastBallNeverCrossesThePaddle() {
        let size = CGSize(width: 440, height: 950)
        // La misma velocidad máxima, empezando desde muchas distancias distintas, a 30 cuadros por segundo.
        for k in 0..<60 {
            let engine = PongEngine(players: players, firstServeToward: 0)
            var now = Date(timeIntervalSince1970: 1000)
            engine.step(now: now, size: size)
            engine.loadBall(distance: 200 + CGFloat(k), speed: 950 * 1.6)
            for _ in 0..<12 {
                now += 1.0 / 30.0
                engine.step(now: now, size: size)
            }
            #expect(engine.scores == [0, 0])
        }
    }

    @Test func againstTheBotThePersonAlwaysPlaysCheckersFromBelow() {
        let store = ProfileStore(fileURL: nil)
        for starter in 0...1 {
            let session = GameSession(definition: CheckersModule.definition, players: store.resolve([.guest(1), .bot(.easy)]), store: nil)
            if starter == 1 { session.rematch() }
            let game = CheckersGame(session: session)
            #expect(game.board.squares[56...].contains { $0?.owner == 0 })
        }
    }
}
