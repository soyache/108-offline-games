import Foundation
import Testing
@testable import Juegos108

struct TrioPixelTests {
    private typealias P = TrioPixelPos

    /// Tablero sin grupos: en cada fila y columna los colores vecinos son distintos.
    private func base() -> [[Int]] {
        (0..<8).map { r in (0..<8).map { c in (r + 2 * c) % 5 } }
    }

    private func tablero(_ mapa: [[Int]], especiales: [P: TrioPixelEspecial] = [:]) -> TrioPixelTablero {
        TrioPixelTablero(colores: 5, semilla: 1, mapa: mapa, especiales: especiales)
    }

    @Test func newBoardsHaveNoGroupsAndAMove() {
        for semilla in UInt64(1)...40 {
            let t = TrioPixelTablero(tipos: 6, semilla: semilla)
            #expect(t.grupos().isEmpty)
            #expect(t.hayJugada)
            #expect(TrioPixelTablero.todas.allSatisfy { t[$0] != nil })
        }
    }

    @Test func threeInARowClearsAndRefills() throws {
        var m = base()
        m[0][0] = 1; m[0][1] = 1; m[0][3] = 1 // 1 1 4 1 → cambiar (0,2) con (0,3)
        var t = tablero(m)
        #expect(t.grupos().isEmpty)
        #expect(t.cambioValido(P(r: 0, c: 2), P(r: 0, c: 3)))
        t.cambiar(P(r: 0, c: 2), P(r: 0, c: 3))
        let pasoOpcional = t.resolver(cambio: (P(r: 0, c: 2), P(r: 0, c: 3)))
        let paso = try #require(pasoOpcional)
        #expect(paso.borradas.count == 3)
        #expect(paso.creadas.isEmpty)
        #expect(paso.puntos == 30)
        t.caer()
        #expect(TrioPixelTablero.todas.allSatisfy { t[$0] != nil })
    }

    @Test func swapThatMatchesNothingIsRejected() {
        let t = tablero(base())
        #expect(!t.cambioValido(P(r: 5, c: 5), P(r: 5, c: 6)))
        #expect(!t.cambioValido(P(r: 5, c: 5), P(r: 6, c: 6))) // no son vecinas
    }

    @Test func fourInARowMakesALineBlast() throws {
        var m = base()
        m[0][0] = 1; m[0][1] = 1; m[0][3] = 1; m[1][2] = 1 // la de abajo sube al hueco
        var t = tablero(m)
        let a = P(r: 1, c: 2), b = P(r: 0, c: 2)
        #expect(t.cambioValido(a, b))
        t.cambiar(a, b)
        let pasoOpcional = t.resolver(cambio: (a, b))
        let paso = try #require(pasoOpcional)
        #expect(paso.creadas[b]?.especial == .rayoH)
        #expect(t[b]?.especial == .rayoH)
        #expect(paso.borradas.count == 4) // las 4 fichas: una se vuelve el rayo
    }

    @Test func lShapeMakesABomb() throws {
        var m = base()
        // Fila 0: 1 1 _ ; columna 2: _ 1 1 → la ficha 1 de (0,3) entra a (0,2) y arma una L.
        m[0][0] = 1; m[0][1] = 1; m[0][3] = 1; m[1][2] = 1; m[2][2] = 1
        var t = tablero(m)
        let a = P(r: 0, c: 3), b = P(r: 0, c: 2)
        t.cambiar(a, b)
        let pasoOpcional = t.resolver(cambio: (a, b))
        let paso = try #require(pasoOpcional)
        #expect(paso.creadas[b]?.especial == .bomba)
    }

    @Test func fiveInARowMakesAPrismThatClearsAColor() throws {
        var m = base()
        m[0][0] = 1; m[0][1] = 1; m[0][3] = 1; m[0][4] = 1; m[1][2] = 1
        var t = tablero(m)
        let a = P(r: 1, c: 2), b = P(r: 0, c: 2)
        t.cambiar(a, b)
        let pasoOpcional = t.resolver(cambio: (a, b))
        let paso = try #require(pasoOpcional)
        #expect(t[b]?.especial == .prisma)
        t.caer()
        while t.resolver() != nil { t.caer() }

        // Cambiar el prisma con una ficha borra todas las de ese color.
        let prisma = try #require(TrioPixelTablero.todas.first { t[$0]?.especial == .prisma })
        let vecina = prisma.r < 7 ? P(r: prisma.r + 1, c: prisma.c) : P(r: prisma.r - 1, c: prisma.c)
        let color = try #require(t[vecina]?.tipo)
        let cuantas = TrioPixelTablero.todas.filter { t[$0]?.tipo == color }.count
        #expect(t.cambioValido(prisma, vecina))
        t.cambiar(prisma, vecina)
        let golpeOpcional = t.resolver(cambio: (vecina, prisma))
        let golpe = try #require(golpeOpcional)
        #expect(golpe.borradas.count >= cuantas + 1)
        #expect(!TrioPixelTablero.todas.contains { t[$0]?.tipo == color })
        _ = paso
    }

    @Test func lineBlastClearsItsWholeRow() throws {
        var m = base()
        // Fila 3 con un rayo dentro de un grupo de 3 en columna.
        m[2][4] = 1; m[4][4] = 1; m[3][4] = 1
        m[3][3] = 2; m[3][5] = 3 // que la fila 3 no forme otra cosa
        var t = tablero(m, especiales: [P(r: 3, c: 4): .rayoH])
        let pasoOpcional = t.resolver()
        let paso = try #require(pasoOpcional)
        #expect(paso.activadas == [.rayoH])
        for c in 0..<8 { #expect(t[P(r: 3, c: c)] == nil) }
        #expect(t[P(r: 2, c: 4)] == nil && t[P(r: 4, c: 4)] == nil)
    }

    @Test func cascadesEndWithAFullBoardWithoutGroups() {
        for semilla in UInt64(1)...20 {
            var t = TrioPixelTablero(tipos: 5, semilla: semilla)
            for _ in 0..<15 {
                guard let (a, b) = t.pista else { t.mezclar(); continue }
                t.cambiar(a, b)
                var primero: (TrioPixelPos, TrioPixelPos)? = (a, b)
                var pasos = 0
                while t.resolver(cambio: primero) != nil {
                    primero = nil
                    t.caer()
                    pasos += 1
                    #expect(pasos < 100)
                    if pasos >= 100 { return }
                }
                #expect(t.grupos().isEmpty)
                #expect(TrioPixelTablero.todas.allSatisfy { t[$0] != nil })
                if !t.hayJugada { t.mezclar() }
                #expect(t.hayJugada)
            }
        }
    }

    @Test func shuffleLeavesAMoveAndNoGroups() {
        var t = TrioPixelTablero(tipos: 6, semilla: 9)
        t.mezclar()
        #expect(t.grupos().isEmpty)
        #expect(t.hayJugada)
    }
}

@MainActor
struct TrioPixelGameTests {
    private func session() -> GameSession {
        let store = ProfileStore(fileURL: nil)
        return GameSession(definition: TrioPixelModule.definition, players: store.resolve([.guest(1)]), store: nil)
    }

    @Test func aGoodSwipeScoresAndSpendsAMove() async throws {
        let game = TrioPixelGame(session: session())
        game.choose(.easy, semilla: 3)
        let (a, b) = try #require(game.tablero?.pista)
        game.deslizar(desde: a, dr: b.r - a.r, dc: b.c - a.c)
        #expect(game.ocupado)
        for _ in 0..<100 where game.ocupado { try await Task.sleep(for: .milliseconds(50)) }
        #expect(!game.ocupado)
        #expect(game.puntos >= 30)
        #expect(game.jugadas == 29)
        let t = try #require(game.tablero)
        #expect(t.grupos().isEmpty)
    }

    @Test func aBadSwipeGoesBackAndKeepsTheMove() async throws {
        let game = TrioPixelGame(session: session())
        game.choose(.easy, semilla: 3)
        let t0 = try #require(game.tablero)
        let malo = try #require(TrioPixelTablero.todas.first { p in
            let q = TrioPixelPos(r: p.r, c: p.c + 1)
            return TrioPixelTablero.dentro(q) && !t0.cambioValido(p, q)
        })
        game.deslizar(desde: malo, dr: 0, dc: 1)
        for _ in 0..<40 where game.ocupado { try await Task.sleep(for: .milliseconds(50)) }
        #expect(game.jugadas == 30)
        #expect(game.puntos == 0)
        #expect(game.tablero?[malo] == t0[malo])
    }
}
