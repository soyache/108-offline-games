import Testing
@testable import Juegos108

struct BattleshipTests {
    @Test func randomFleetIsValid() {
        for _ in 0..<50 {
            let grid = BattleshipGrid.random()
            #expect(grid.ships.map(\.length) == BattleshipGrid.fleet)
            let cells = grid.ships.flatMap(\.cells)
            #expect(Set(cells).count == cells.count)
            // Los barcos no se tocan, ni en diagonal.
            for (i, ship) in grid.ships.enumerated() {
                let others = Set(grid.ships.enumerated().filter { $0.offset != i }.flatMap { $0.element.cells })
                for c in ship.cells {
                    #expect(BattleshipGrid.neighborhood(of: c).allSatisfy { !others.contains($0) })
                }
            }
        }
    }

    @Test func firingReportsMissHitAndSunk() {
        var grid = BattleshipGrid(ships: [BattleshipShip(length: 2, cells: [0, 1])])
        #expect(grid.fire(at: 50) == .miss)
        #expect(grid.fire(at: 0) == .hit)
        #expect(grid.fire(at: 0) == nil)
        #expect(grid.fire(at: 1) == .sunk(length: 2))
        #expect(grid.allSunk)
    }

    @Test func hardBotFollowsUpAHit() {
        var grid = BattleshipGrid(ships: [
            BattleshipShip(length: 3, cells: [44, 45, 46]),
            BattleshipShip(length: 2, cells: [0, 10]),
        ])
        grid.fire(at: 44)
        let next = BattleshipAI.target(on: grid, difficulty: .hard)!
        #expect(BattleshipGrid.adjacent(to: 44).contains(next))
    }

    @Test func everyBotFinishesAGame() {
        for difficulty in BotDifficulty.allCases {
            var grid = BattleshipGrid.random()
            var shots = 0
            while !grid.allSunk, let cell = BattleshipAI.target(on: grid, difficulty: difficulty) {
                grid.fire(at: cell)
                shots += 1
            }
            #expect(grid.allSunk)
            #expect(shots <= 100)
        }
    }
}
