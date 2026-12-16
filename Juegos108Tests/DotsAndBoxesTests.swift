import Testing
@testable import Juegos108

struct DotsAndBoxesTests {
    @Test func lineCountsAndGeometry() {
        let board = DotsAndBoxesBoard(n: 5)
        #expect(board.lines.count == 60)
        #expect(board.boxes(ofLine: board.h(0, 0)) == [0])
        #expect(board.boxes(ofLine: board.h(1, 0)) == [0, 5])
        #expect(board.boxes(ofLine: board.v(0, 1)) == [0, 1])
        #expect(Set(board.sides(ofBox: 6)).count == 4)
    }

    @Test func closingABoxScoresIt() {
        var board = DotsAndBoxesBoard(n: 3)
        let sides = board.sides(ofBox: 0)
        for line in sides.dropLast() { #expect(board.draw(line, by: 1).isEmpty) }
        #expect(board.draw(sides.last!, by: 0) == [0])
        #expect(board.score(of: 0) == 1)
    }

    @Test func botsTakeFreeBoxesAndAvoidThirdSides() {
        var board = DotsAndBoxesBoard(n: 3)
        let sides = board.sides(ofBox: 4)
        for line in sides.dropLast() { board.draw(line, by: 0) }
        #expect(DotsAndBoxesAI.move(on: board, me: 1, difficulty: .hard) == sides.last)
        #expect(DotsAndBoxesAI.move(on: board, me: 1, difficulty: .medium) == sides.last)

        var quiet = DotsAndBoxesBoard(n: 3)
        quiet.draw(quiet.h(0, 0), by: 0)
        quiet.draw(quiet.v(0, 0), by: 1)
        let move = DotsAndBoxesAI.move(on: quiet, me: 0, difficulty: .hard)!
        var after = quiet
        after.draw(move, by: 0)
        #expect(after.closingLines.isEmpty)
    }

    @Test func botsCanPlayAWholeGame() {
        for difficulty in BotDifficulty.allCases {
            var board = DotsAndBoxesBoard(n: 4)
            var player = 0
            while let line = DotsAndBoxesAI.move(on: board, me: player, difficulty: difficulty) {
                if board.draw(line, by: player).isEmpty { player = 1 - player }
            }
            #expect(board.isOver)
            #expect(board.score(of: 0) + board.score(of: 1) == 16)
        }
    }
}
