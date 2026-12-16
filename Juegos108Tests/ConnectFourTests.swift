import Testing
@testable import Juegos108

struct ConnectFourTests {
    @Test func piecesFallToTheBottom() {
        var board = ConnectFourBoard()
        #expect(board.drop(0, in: 3) == 5)
        #expect(board.drop(1, in: 3) == 4)
        #expect(board[5, 3] == 0 && board[4, 3] == 1)
    }

    @Test func detectsHorizontalVerticalAndDiagonalWins() {
        var h = ConnectFourBoard()
        for c in 0..<4 { h.drop(0, in: c) }
        #expect(h.winner()?.player == 0)

        var v = ConnectFourBoard()
        for _ in 0..<4 { v.drop(1, in: 6) }
        #expect(v.winner()?.player == 1)

        // Escalera diagonal ↗ para el jugador 0.
        var d = ConnectFourBoard()
        d.drop(0, in: 0)
        d.drop(1, in: 1); d.drop(0, in: 1)
        d.drop(1, in: 2); d.drop(1, in: 2); d.drop(0, in: 2)
        d.drop(1, in: 3); d.drop(1, in: 3); d.drop(1, in: 3); d.drop(0, in: 3)
        #expect(d.winner()?.player == 0)
        #expect(d.winner()?.line.count == 4)
    }

    @Test func fullColumnRejectsDrops() {
        var board = ConnectFourBoard()
        for i in 0..<6 { board.drop(i % 2, in: 0) }
        #expect(!board.canDrop(in: 0))
        #expect(board.drop(0, in: 0) == nil)
    }

    @Test func hardBotWinsAndBlocks() {
        var win = ConnectFourBoard()
        for c in 0..<3 { win.drop(1, in: c) }
        #expect(ConnectFourAI.move(on: win, me: 1, difficulty: .hard) == 3)

        var block = ConnectFourBoard()
        for _ in 0..<3 { block.drop(0, in: 5) }
        #expect(ConnectFourAI.move(on: block, me: 1, difficulty: .hard) == 5)
    }
}
