import Testing
@testable import Juegos108

struct CheckersTests {
    @Test func openingHasSevenMoves() {
        let board = CheckersBoard(bottom: 0)
        #expect(board.count(of: 0) == 12 && board.count(of: 1) == 12)
        #expect(board.legalMoves(for: 0).count == 7)
        #expect(board.legalMoves(for: 1).count == 7)
    }

    @Test func capturesAreMandatoryAndChain() {
        var board = CheckersBoard(bottom: 0)
        board.squares = Array(repeating: nil, count: 64)
        // Peón del jugador 0 en (6,1); rivales en (5,2) y (3,4): doble salto hasta (2,5).
        board.squares[6 * 8 + 1] = CheckersPiece(owner: 0, id: 1)
        board.squares[5 * 8 + 2] = CheckersPiece(owner: 1, id: 2)
        board.squares[3 * 8 + 4] = CheckersPiece(owner: 1, id: 3)
        board.squares[7 * 8 + 6] = CheckersPiece(owner: 0, id: 4)
        let moves = board.legalMoves(for: 0)
        #expect(moves.count == 1)
        #expect(moves[0].path == [49, 35, 21])
        #expect(moves[0].captured.count == 2)
        board.apply(moves[0])
        #expect(board.count(of: 1) == 0)
    }

    @Test func manIsCrownedOnLastRow() {
        var board = CheckersBoard(bottom: 0)
        board.squares = Array(repeating: nil, count: 64)
        board.squares[1 * 8 + 2] = CheckersPiece(owner: 0, id: 1)
        board.squares[7 * 8 + 0] = CheckersPiece(owner: 1, id: 2)
        let move = board.legalMoves(for: 0).first { $0.to == 1 }!
        board.apply(move)
        #expect(board.squares[1]?.isKing == true)
    }

    @Test func hardBotTakesFreePiece() {
        var board = CheckersBoard(bottom: 0)
        board.squares = Array(repeating: nil, count: 64)
        board.squares[2 * 8 + 3] = CheckersPiece(owner: 1, id: 1)
        board.squares[3 * 8 + 4] = CheckersPiece(owner: 0, id: 2)
        board.squares[7 * 8 + 0] = CheckersPiece(owner: 0, id: 3)
        let move = CheckersAI.move(on: board, me: 1, difficulty: .hard)
        #expect(move?.captured == [3 * 8 + 4])
    }
}
