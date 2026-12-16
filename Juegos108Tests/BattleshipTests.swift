import Foundation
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

    @Test func alDestruirUnBarcoSuAlrededorQuedaMarcado() {
        var grid = BattleshipGrid(ships: [
            BattleshipShip(length: 2, cells: [44, 45]),
            BattleshipShip(length: 2, cells: [0, 10]),
        ])
        grid.fire(at: 44)
        // Solo tocado: todavía hay que buscarle el resto.
        #expect(grid.isWorthFiring(at: 45) && grid.isWorthFiring(at: 34))
        grid.fire(at: 45)
        for cell in [33, 34, 35, 36, 43, 46, 53, 54, 55, 56] { #expect(!grid.isWorthFiring(at: cell)) }
        #expect(grid.isWorthFiring(at: 0) && grid.isWorthFiring(at: 47))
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

    // MARK: Acomodar la flota

    @Test func laFormacionInicialEsValida() {
        let grid = BattleshipGrid.formation()
        #expect(grid.ships.map(\.length) == BattleshipGrid.fleet)
        for i in grid.ships.indices { #expect(grid.fits(i, at: grid.ships[i].cells)) }
    }

    @Test func moverNoSaleDelMarYMarcaLosQueSeTocan() {
        var grid = BattleshipGrid.formation()
        #expect(grid.crowded.isEmpty)
        // El de 5 empieza en la fila 1, columna 2; el de 4, en la fila 3.
        #expect(grid.shifted(0, rows: -9, columns: 99) == [5, 6, 7, 8, 9])
        grid.place(0, at: grid.shifted(0, rows: 1, columns: 0))
        #expect(grid.crowded == [0, 1])
        grid.place(0, at: [5, 6, 7, 8, 9])
        #expect(grid.crowded.isEmpty)
    }

    @Test func girarUsaLaCasillaTocadaSinSalirseDelMar() {
        var solo = BattleshipGrid(ships: [BattleshipShip(length: 3, cells: [44, 45, 46])])
        #expect(solo.rotated(0, around: 45) == [35, 45, 55])
        solo.place(0, at: [35, 45, 55])
        #expect(!solo.ships[0].isHorizontal)
        #expect(solo.rotated(0, around: 45) == [44, 45, 46])
        // Pegado a la orilla se recorre para caber.
        let orilla = BattleshipGrid(ships: [BattleshipShip(length: 3, cells: [7, 8, 9])])
        #expect(orilla.rotated(0, around: 9) == [9, 19, 29])
        // Si tocan junto al barco, gira sobre su primera casilla.
        #expect(orilla.rotated(0, around: 17) == [7, 17, 27])
    }

    @MainActor
    @Test func noSeEmpiezaConBarcosPegados() {
        let store = ProfileStore.preview()
        let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.easy))]
        let game = BattleshipGame(session: GameSession(definition: BattleshipModule.definition, players: players, store: nil))
        let cells = game.grids[0].ships[0].cells
        game.move(0, to: game.grids[0].shifted(0, rows: 1, columns: 0))
        game.confirmPlacement()
        #expect(game.phase == .placing(0))
        game.move(0, to: cells)
        game.confirmPlacement()
        #expect(game.phase == .battle)
    }

    @MainActor
    @Test func entreDosPersonasCadaQuienJuegaEnSuMitad() {
        let store = ProfileStore.preview()
        let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.profile(store.profiles[1].id))]
        let game = BattleshipGame(session: GameSession(definition: BattleshipModule.definition, players: players, store: nil))
        let first = game.current
        // Acomoda uno, tapado hasta que diga que está listo, y luego el otro.
        #expect(game.phase == .placing(first) && game.curtainFor == first)
        game.liftCurtain()
        game.confirmPlacement()
        #expect(game.phase == .placing(1 - first) && game.curtainFor == 1 - first)
        #expect(game.isFleetReady(first) && !game.isFleetReady(1 - first))
        game.liftCurtain()
        game.confirmPlacement()
        // En el combate ya nadie tapa la pantalla, y solo dispara quien tiene el turno.
        #expect(game.phase == .battle && game.curtainFor == nil)
        game.tap(0, by: 1 - first)
        #expect(game.grids[first].shots.isEmpty)
        game.tap(0, by: first)
        #expect(game.grids[1 - first].shots == [0])
    }

    @Test func lasMitadesMiranACadaExtremoYLibranElPliegue() {
        let alta = BattleshipSeats(size: CGSize(width: 680, height: 960), fold: CGRect(x: 0, y: 470, width: 680, height: 20))
        #expect(alta.places.map(\.angle) == [0, 180])
        #expect(alta.places[0].center.y - alta.places[0].size.height / 2 == 490)
        #expect(alta.places[1].center.y + alta.places[1].size.height / 2 == 470)
        let ancha = BattleshipSeats(size: CGSize(width: 600, height: 450), fold: nil)
        #expect(ancha.places.map(\.angle) == [90, -90])
        #expect(ancha.places.allSatisfy { $0.size == CGSize(width: 450, height: 300) })
    }

    @Test func losDibujosMidenLoQueElBarco() {
        for (i, length) in BattleshipGrid.fleet.enumerated() {
            let rows = BattleshipSprites.rows(length: length, index: i)
            #expect(rows.count == BattleshipSprites.pixelsPerCell)
            #expect(rows.allSatisfy { $0.count == length * BattleshipSprites.pixelsPerCell })
            let parado = BattleshipSprites.vertical(rows)
            #expect(parado.count == length * BattleshipSprites.pixelsPerCell)
            #expect(parado.allSatisfy { $0.count == BattleshipSprites.pixelsPerCell })
        }
    }
}
