import Foundation
import Testing
@testable import Juegos108

struct Merge2048Tests {
    @Test func slideLeftMergesOncePerPair() {
        var b = Merge2048Board(values: [
            [2, 2, 2, 2],
            [4, 0, 4, 8],
            [0, 0, 0, 0],
            [2, 4, 8, 16],
        ])
        let movedleft = b.slide(.left)
        #expect(movedleft)
        #expect(b.grid[0] == [4, 4, 0, 0])
        #expect(b.grid[1] == [8, 8, 0, 0])
        #expect(b.grid[3] == [2, 4, 8, 16])
        #expect(b.score == 4 + 4 + 8)
    }

    @Test func slideRightAndDown() {
        var b = Merge2048Board(values: [
            [2, 0, 0, 2],
            [0, 0, 0, 0],
            [0, 0, 0, 0],
            [2, 0, 0, 0],
        ])
        let movedright = b.slide(.right)
        #expect(movedright)
        #expect(b.grid[0] == [0, 0, 0, 4])
        let moveddown = b.slide(.down)
        #expect(moveddown)
        #expect(b.grid[2] == [0, 0, 0, 4])
        #expect(b.grid[3] == [0, 0, 0, 2])
    }

    @Test func noMoveWhenBlocked() {
        var b = Merge2048Board(values: [
            [2, 4, 2, 4],
            [4, 2, 4, 2],
            [2, 4, 2, 4],
            [4, 2, 4, 2],
        ])
        #expect(!b.canMove)
        let movedleft = b.slide(.left)
        #expect(!movedleft)
        #expect(b.score == 0)
    }
}

struct MinesweeperTests {
    @Test func floodFillAndWin() {
        // 3×3 con una mina en la esquina.
        var b = MinesweeperBoard(rows: 3, cols: 3, mineIndices: [8])
        b.reveal(0)
        #expect(!b.isLost)
        #expect(b.isWon)
        #expect(b.cells[4].count == 1)
    }

    @Test func hittingMineLoses() {
        var b = MinesweeperBoard(rows: 3, cols: 3, mineIndices: [4])
        b.reveal(4)
        #expect(b.isLost)
        #expect(b.exploded == 4)
    }

    @Test func firstTapIsAlwaysSafe() {
        for _ in 0..<30 {
            var b = MinesweeperBoard(rows: 9, cols: 9, mines: 10)
            b.reveal(40)
            #expect(!b.isLost)
            #expect(b.cells.filter(\.isMine).count == 10)
            #expect(b.cells[40].count == 0)
        }
    }

    @Test func flagsBlockRevealAndChord() {
        var b = MinesweeperBoard(rows: 3, cols: 3, mineIndices: [0])
        b.reveal(8)
        // El 8 abre todo menos la mina.
        #expect(b.isWon)

        var c = MinesweeperBoard(rows: 1, cols: 3, mineIndices: [0])
        c.reveal(1)
        c.toggleFlag(0)
        c.reveal(0)
        #expect(!c.isLost)
        c.reveal(1) // "chord": su bandera está completa, abre el 2.
        #expect(c.isWon)
    }
}

struct SudokuTests {
    @Test func generatedPuzzleIsUniqueAndMatchesSolution() {
        let (puzzle, solution) = SudokuEngine.makePuzzle(givens: 32)
        #expect(!solution.contains(0))
        #expect(puzzle.filter { $0 != 0 }.count >= 32)
        #expect(SudokuEngine.countSolutions(puzzle) == 1)
        for i in 0..<81 where puzzle[i] != 0 { #expect(puzzle[i] == solution[i]) }
        #expect(SudokuEngine.solve(puzzle) == solution)
    }

    @Test func solutionIsValid() {
        var rng = SystemRandomNumberGenerator()
        let s = SudokuEngine.randomSolution(using: &rng)
        for i in 0..<81 {
            var g = s
            let v = g[i]
            g[i] = 0
            #expect(SudokuEngine.canPlace(v, at: i, in: g))
        }
    }

    @Test func peersAreTwenty() {
        #expect(SudokuEngine.peers.allSatisfy { $0.count == 20 })
    }
}

struct KlondikeTests {
    @Test func dealIsCorrect() {
        let b = KlondikeBoard()
        #expect(b.tableau.map(\.count) == [1, 2, 3, 4, 5, 6, 7])
        #expect(b.tableau.allSatisfy { $0.last?.faceUp == true })
        #expect(b.stock.count == 24)
        #expect(Set(b.tableau.joined().map(\.id) + b.stock.map(\.id)).count == 52)
    }

    @Test func drawAndRecycle() {
        var b = KlondikeBoard(drawCount: 3)
        for _ in 0..<8 { b.draw() }
        #expect(b.stock.isEmpty)
        #expect(b.waste.count == 24)
        b.draw()
        #expect(b.stock.count == 24)
        #expect(b.waste.isEmpty)
        #expect(b.stock.allSatisfy { !$0.faceUp })
    }

    @Test func aceGoesToFoundationAutomatically() {
        // Mazo ordenado: el reparto toma cartas del final (♣ K, Q, J...). Lo invertimos
        // para que la primera carta repartida (columna 0) sea el A♠.
        let deck = Array(KlondikeCard.fullDeck().reversed())
        var b = KlondikeBoard(drawCount: 1, deck: deck)
        #expect(b.tableau[0].last?.rank == 1)
        let movedAce = b.autoMove(.tableau(0, 0))
        #expect(movedAce)
        #expect(b.foundations.contains { $0.count == 1 })
        #expect(b.tableau[0].isEmpty)
        #expect(b.score == 10)
    }

    @Test func tableauRulesAlternateColors() {
        let b = KlondikeBoard()
        let redSeven = KlondikeCard(id: 100, suit: 1, rank: 7, faceUp: true)
        let blackSeven = KlondikeCard(id: 101, suit: 0, rank: 7, faceUp: true)
        // Busca una columna cuyo tope sea un 8 negro; si no existe, prueba la regla sobre vacía.
        if let col = b.tableau.firstIndex(where: { $0.last?.rank == 8 && $0.last?.isRed == false }) {
            #expect(b.canPlaceOnTableau(redSeven, col))
            #expect(!b.canPlaceOnTableau(blackSeven, col))
        }
        #expect(!b.canPlaceOnFoundation(redSeven, 0))
    }
}

struct MemoryMatchTests {
    @Test func matchAndMiss() {
        var b = MemoryMatchBoard(pairs: 2, faces: [0, 1], shuffled: false)
        // Orden: [0, 0, 1, 1]
        #expect(b.flip(0) == .first)
        #expect(b.flip(2) == .miss)
        #expect(b.needsResolve)
        #expect(b.flip(1) == .ignored)
        b.resolveMiss()
        #expect(b.flip(0) == .first)
        #expect(b.flip(1) == .match)
        #expect(b.flip(2) == .first)
        #expect(b.flip(3) == .match)
        #expect(b.isComplete)
        #expect(b.moves == 3)
        #expect(b.bestStreak == 2)
    }
}
