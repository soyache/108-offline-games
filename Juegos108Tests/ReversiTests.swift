import Testing
@testable import Juegos108

struct ReversiTests {
    @Test func openingHasFourMovesForEachSide() {
        let board = ReversiBoard(first: 0)
        #expect(board.count(of: 0) == 2 && board.count(of: 1) == 2)
        #expect(board.legalMoves(for: 0).count == 4)
        #expect(board.legalMoves(for: 1).count == 4)
    }

    @Test func playingFlipsEnclosedDiscs() {
        var board = ReversiBoard(first: 0)
        let move = board.legalMoves(for: 0)[0]
        let flipped = board.play(0, at: move)
        #expect(flipped.count == 1)
        #expect(board.count(of: 0) == 4 && board.count(of: 1) == 1)
    }

    @Test func botsTakeCorners() {
        // Esquina 0 disponible para el jugador 0: fila 0 vacía, (1,1) rival, (2,2) propio.
        var cells = [Int?](repeating: nil, count: 64)
        cells[9] = 1; cells[18] = 0
        cells[27] = 1; cells[36] = 0
        let board = ReversiBoard(cells: cells)
        #expect(board.legalMoves(for: 0).contains(0))
        #expect(ReversiAI.move(on: board, me: 0, difficulty: .hard) == 0)
    }

    @Test func gameEndsWhenNoOneCanMove() {
        var cells = [Int?](repeating: 0, count: 64)
        cells[0] = nil
        #expect(ReversiBoard(cells: cells).isOver)
    }
}
