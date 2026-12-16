import Foundation
import Testing
@testable import Juegos108

@MainActor
struct ProfileStoreTests {
    @Test func recordsWinsLossesAndHeadToHead() {
        let store = ProfileStore(fileURL: nil)
        let matt = store.addProfile(name: "Matt", color: .azul)
        let pedro = store.addProfile(name: "Pedro", color: .rojo)
        let players = [store.resolve(.profile(matt.id)), store.resolve(.profile(pedro.id))]

        store.recordMatch(gameID: "tictactoe", players: players, winnerIndex: 0)
        store.recordMatch(gameID: "tictactoe", players: players, winnerIndex: 0)
        store.recordMatch(gameID: "pong", players: players, winnerIndex: 1)
        store.recordMatch(gameID: "pong", players: players, winnerIndex: nil)

        #expect(store.profile(matt.id)?.totalWins == 2)
        #expect(store.profile(pedro.id)?.totalWins == 1)
        #expect(store.profile(pedro.id)?.stats(for: "tictactoe").losses == 2)
        #expect(store.profile(matt.id)?.stats(for: "pong").draws == 1)

        let h = store.headToHead(matt.id, pedro.id)
        #expect(h.aWins == 2 && h.bWins == 1 && h.draws == 1)
        let ttt = store.headToHead(matt.id, pedro.id, gameID: "tictactoe")
        #expect(ttt.aWins == 2 && ttt.bWins == 0)
    }

    @Test func botsAndGuestsDoNotGetStats() {
        let store = ProfileStore(fileURL: nil)
        let ana = store.addProfile(name: "Ana", color: .morado)
        let players = [store.resolve(.profile(ana.id)), store.resolve(.bot(.hard))]
        store.recordMatch(gameID: "pong", players: players, winnerIndex: 1)
        #expect(store.profile(ana.id)?.totalLosses == 1)
        #expect(store.history.count == 1)
        #expect(players[1].isBot && players[1].botDifficulty == .hard)
    }

    @Test func persistsToDisk() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("store-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = ProfileStore(fileURL: url)
        let p = store.addProfile(name: "Leo", color: .verde, emoji: "🦊")
        store.recordSolo(gameID: "solo-test", player: store.resolve(.profile(p.id)), score: 120)

        let reloaded = ProfileStore(fileURL: url)
        #expect(reloaded.profiles.count == 1)
        #expect(reloaded.profiles.first?.emoji == "🦊")
        #expect(reloaded.profiles.first?.stats(for: "solo-test").bestScore == 120)
    }

    @Test func registryIDsAreUnique() {
        let ids = GameRegistry.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}

struct TicTacToeTests {
    @Test func detectsWinner() {
        var board = TicTacToeBoard()
        board.cells[0] = 1; board.cells[4] = 1; board.cells[8] = 1
        #expect(board.winner()?.player == 1)
        #expect(board.winner()?.line == [0, 4, 8])
    }

    @Test func hardBotTakesWinAndBlocks() {
        var board = TicTacToeBoard()
        // Bot (1) puede ganar en 2.
        board.cells[0] = 1; board.cells[1] = 1; board.cells[3] = 0; board.cells[4] = 0
        #expect(TicTacToeAI.move(on: board, me: 1, difficulty: .hard) == 2)

        var block = TicTacToeBoard()
        // Humano (0) amenaza 6; bot debe bloquear.
        block.cells[0] = 0; block.cells[3] = 0; block.cells[4] = 1
        #expect(TicTacToeAI.move(on: block, me: 1, difficulty: .hard) == 6)
    }

    @Test func hardBotNeverLosesAgainstRandomPlayer() {
        for _ in 0..<12 {
            var board = TicTacToeBoard()
            var turn = Int.random(in: 0...1)
            while board.winner() == nil && !board.isFull {
                let move = turn == 1
                    ? TicTacToeAI.move(on: board, me: 1, difficulty: .hard)!
                    : board.emptyCells.randomElement()!
                board.cells[move] = turn
                turn = 1 - turn
            }
            #expect(board.winner()?.player != 0)
        }
    }
}

struct DartsTests {
    @Test func laBarraVaYVieneSinSalirse() {
        let tope = DartsPunteria.tope, pasada = Double(tope * 2 / DartsPunteria.velocidad)
        #expect(abs(DartsPunteria.posicion(tras: 0) + tope) < 0.001)
        #expect(abs(DartsPunteria.posicion(tras: pasada / 2)) < 0.001)
        #expect(abs(DartsPunteria.posicion(tras: pasada) - tope) < 0.001)
        #expect(abs(DartsPunteria.posicion(tras: pasada * 2) + tope) < 0.001)
        for i in 0..<500 { #expect(abs(DartsPunteria.posicion(tras: Double(i) * 0.037)) <= tope + 0.001) }
    }

    @MainActor
    @Test func dosToquesLanzanUnDardo() throws {
        let store = ProfileStore.preview()
        let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.profile(store.profiles[1].id))]
        let game = DartsGame(session: GameSession(definition: DartsModule.definition, players: players, store: nil))
        game.start()
        let media = Double(DartsPunteria.tope / DartsPunteria.velocidad)
        // Barras a la mitad del recorrido: los dos toques caen al centro.
        let primero = try #require(game.punteria).desde.addingTimeInterval(media)
        game.tap(at: primero)
        #expect(game.turnDarts.isEmpty)
        game.tap(at: primero.addingTimeInterval(0.05)) // rebote del dedo: no cuenta
        #expect(game.turnDarts.isEmpty)
        game.tap(at: primero.addingTimeInterval(media))
        let dardo = try #require(game.turnDarts.first)
        #expect(hypot(dardo.position.x, dardo.position.y) < 0.1)
        #expect(game.punteria != nil) // ya corre la barra del segundo dardo
    }

    @Test func scoresRings() {
        #expect(DartsBoard.score(at: .zero).points == 50)
        #expect(DartsBoard.score(at: CGPoint(x: 0, y: -0.07)).points == 25)
        #expect(DartsBoard.score(at: DartsBoard.point(number: 20, radius: DartsBoard.aimTriple)).label == "T20")
        #expect(DartsBoard.score(at: DartsBoard.point(number: 16, radius: DartsBoard.aimDouble)).label == "D16")
        #expect(DartsBoard.score(at: DartsBoard.point(number: 3, radius: DartsBoard.aimSingle)).label == "3")
        #expect(DartsBoard.score(at: CGPoint(x: 0, y: -1.05)) == .miss)
    }

    @Test func everyNumberMapsToItsSegment() {
        for n in DartsBoard.numbers {
            #expect(DartsBoard.score(at: DartsBoard.point(number: n, radius: 0.5)).base == n)
        }
    }

    @Test func botCheckoutTargetsAreExact() {
        #expect(DartsBoard.score(at: DartsAI.target(remaining: 32, difficulty: .hard)).points == 32)
        #expect(DartsBoard.score(at: DartsAI.target(remaining: 17, difficulty: .easy)).points == 17)
        #expect(DartsBoard.score(at: DartsAI.target(remaining: 50, difficulty: .medium)).points == 50)
        #expect(DartsBoard.score(at: DartsAI.target(remaining: 57, difficulty: .hard)).points == 57)
    }
}
