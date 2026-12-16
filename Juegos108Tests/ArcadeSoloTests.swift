import Foundation
import Testing
@testable import Juegos108

@MainActor
struct BloquesTests {
    @Test func rotatingFourTimesReturnsToStart() {
        for kind in BloquesKind.allCases {
            #expect(Set(kind.cells(rotation: 4)) == Set(kind.cells(rotation: 0)))
            #expect(kind.cells(rotation: 1).count == 4)
        }
    }

    @Test func hardDropClearsALineAndScores() {
        let engine = BloquesEngine(seed: 1)
        var board: [[BloquesKind?]] = Array(repeating: Array(repeating: nil, count: BloquesEngine.columns), count: BloquesEngine.rows)
        // Última fila llena salvo las 4 columnas de la derecha.
        for x in 0..<6 { board[BloquesEngine.rows - 1][x] = .o }
        // Pieza I acostada sobre las columnas 6…9.
        let piece = BloquesPiece(kind: .i, x: 6, y: 5)
        engine.load(board: board, current: piece)
        engine.hardDrop()
        engine.finishPendingClear()
        #expect(engine.lines == 1)
        #expect(engine.score >= BloquesEngine.lineScores[1])
        #expect(engine.board[BloquesEngine.rows - 1].allSatisfy { $0 == nil })
        #expect(!engine.isOver)
    }

    @Test func pieceCannotLeaveTheBoard() {
        let engine = BloquesEngine(seed: 2)
        let empty: [[BloquesKind?]] = Array(repeating: Array(repeating: nil, count: BloquesEngine.columns), count: BloquesEngine.rows)
        engine.load(board: empty, current: BloquesPiece(kind: .o, x: 0, y: 5))
        #expect(!engine.tryMove(-1, 0))
        #expect(engine.tryMove(1, 0))
    }

    @Test func blockedSpawnEndsTheGame() {
        let engine = BloquesEngine(seed: 3)
        let full: [[BloquesKind?]] = Array(repeating: Array(repeating: .z, count: BloquesEngine.columns), count: BloquesEngine.rows)
        engine.load(board: full, current: nil)
        engine.spawn()
        #expect(engine.isOver)
    }
}

@MainActor
struct SerpienteTests {
    @Test func eatingGrowsAndScores() {
        let engine = SerpienteEngine(seed: 1)
        let body = [SerpientePoint(5, 5), SerpientePoint(4, 5), SerpientePoint(3, 5)]
        engine.load(body: body, direction: .right, food: SerpientePoint(6, 5))
        engine.advance()
        #expect(engine.body.count == 4)
        #expect(engine.score == SerpienteEngine.foodPoints)
        #expect(engine.body.first == SerpientePoint(6, 5))
    }

    @Test func cannotReverseIntoItself() {
        let engine = SerpienteEngine(seed: 2)
        engine.load(body: [SerpientePoint(5, 5), SerpientePoint(4, 5), SerpientePoint(3, 5)], direction: .right, food: SerpientePoint(0, 0))
        engine.turn(.left)
        engine.advance()
        #expect(engine.body.first == SerpientePoint(6, 5))
        #expect(!engine.isOver)
    }

    @Test func hittingTheWallEndsTheGame() {
        let engine = SerpienteEngine(seed: 3)
        let x = SerpienteEngine.columns - 1
        engine.load(body: [SerpientePoint(x, 5), SerpientePoint(x - 1, 5)], direction: .right, food: SerpientePoint(0, 0))
        engine.advance()
        #expect(engine.isOver)
    }
}

@MainActor
struct LadrillosTests {
    @Test func everyLevelHasBricks() {
        for level in 0..<12 {
            var count = 0
            for r in 0..<8 {
                for c in 0..<LadrillosEngine.columns where LadrillosEngine.pattern(level, column: c, row: r) { count += 1 }
            }
            #expect(count > 10)
        }
    }

    @Test func ballBreaksBrickAndBounces() {
        let engine = LadrillosEngine(seed: 1)
        let rect = CGRect(x: 160, y: 100, width: 40, height: 16)
        let brick = LadrillosBrick(rect: rect, hits: 1, maxHits: 1, color: .red, points: 10)
        let other = LadrillosBrick(rect: CGRect(x: 10, y: 10, width: 40, height: 16), hits: 1, maxHits: 1, color: .red, points: 10)
        engine.load(bricks: [brick, other], ball: LadrillosBall(position: CGPoint(x: 180, y: 140), velocity: CGVector(dx: 0, dy: -300)))
        for _ in 0..<20 { engine.update(dt: 1.0 / 60.0) }
        #expect(!engine.bricks[0].alive)
        #expect(engine.score > 0)
        #expect((engine.balls.first?.velocity.dy ?? 0) > 0)
    }
}

@MainActor
struct DefensaTests {
    @Test func shotDestroysAlienAndScores() {
        let engine = DefensaEngine(seed: 1)
        var alive = Array(repeating: Array(repeating: false, count: DefensaEngine.columns), count: DefensaEngine.rows)
        alive[0][0] = true
        alive[4][7] = true
        engine.load(alive: alive, formation: CGPoint(x: 60, y: 100))
        let target = engine.alienCenter(row: 0, column: 0)
        engine.load(alive: alive, formation: CGPoint(x: 60, y: 100), shots: [target])
        engine.resolveHits()
        #expect(engine.alive[0][0] == false)
        #expect(engine.score == DefensaEngine.points(row: 0))
        #expect(engine.aliveCount == 1)
    }

    @Test func enemyShotCostsALife() {
        let engine = DefensaEngine(seed: 2)
        let alive = Array(repeating: Array(repeating: true, count: DefensaEngine.columns), count: DefensaEngine.rows)
        engine.load(alive: alive, formation: CGPoint(x: 60, y: 100), enemyShots: [CGPoint(x: engine.shipX, y: DefensaEngine.shipY)])
        engine.resolveHits()
        #expect(engine.lives == DefensaEngine.startLives - 1)
    }
}

@MainActor
struct LaberintoTests {
    @Test func mazeIsSymmetricAndConnected() {
        let map = LaberintoEngine.map
        #expect(Set(map.map(\.count)).count == 1)
        let engine = LaberintoEngine(seed: 1)
        #expect(engine.dots.count > 100)
        #expect(engine.powers.count == 4)
        // Todos los puntos alcanzables desde la salida.
        var seen: Set<LaberintoTile> = [LaberintoTile(9, 16)]
        var stack = [LaberintoTile(9, 16)]
        while let t = stack.popLast() {
            for d in LaberintoDir.allCases {
                let col = ((t.col + d.dx) % engine.columns + engine.columns) % engine.columns
                let n = LaberintoTile(col, t.row + d.dy)
                if !seen.contains(n), engine.canEnter(n.col, n.row) {
                    seen.insert(n)
                    stack.append(n)
                }
            }
        }
        #expect(engine.dots.isSubset(of: seen))
        #expect(engine.powers.isSubset(of: seen))
    }

    @Test func playerEatsDotsAndStopsAtWalls() {
        let engine = LaberintoEngine(seed: 2)
        engine.parkGhosts()
        // Fila de abajo: pasillo largo de puntos.
        engine.load(player: LaberintoActor(x: 9.5, y: 18.5, dir: nil), desired: .left)
        for _ in 0..<240 { engine.update(dt: 1.0 / 60.0) }
        #expect(engine.score > 0)
        #expect(engine.player.x >= 1.5 - 0.001)
        #expect(engine.player.tile.row == 18 || engine.player.tile.col == 1)
    }

    @Test func gridMoveNeverEntersWalls() {
        let engine = LaberintoEngine(seed: 3)
        var actor = LaberintoActor(x: 1.5, y: 1.5, dir: nil)
        engine.move(&actor, distance: 5) { col, row, current in
            engine.canEnter(col, row - 1) ? .up : nil
        }
        #expect(actor.x == 1.5 && actor.y == 1.5)
    }
}
