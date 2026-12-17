import Foundation
import Testing
import UIKit
@testable import Juegos108

@MainActor
struct CaraACaraTests {
    private func partida(_ definition: GameDefinition, bot: Bool = false) -> GameSession {
        let store = ProfileStore.preview()
        let rival: Participant = bot ? .bot(.easy) : .guest(2)
        return GameSession(definition: definition, players: store.resolve([.guest(1), rival]), store: nil)
    }

    @Test func losJuegosPorTurnosSeVolteanHaciaElJugadorDos() {
        for definition in [TanksModule.definition, DartsModule.definition, ConnectFourModule.definition] {
            let session = partida(definition)
            #expect(session.giroDelTurno == 0)
            session.mirar(a: 1)
            #expect(session.giroDelTurno == 180)
            session.mirar(a: 0)
            #expect(session.giroDelTurno == 0)
        }
    }

    @Test func contraLaComputadoraLaPantallaNoSeVoltea() {
        let session = partida(TanksModule.definition, bot: true)
        session.mirar(a: 1)
        #expect(session.giroDelTurno == 0)
        session.finish(winner: 1)
        #expect(session.giroDelResultado(acostada: false) == 0)
    }

    @Test func conCadaQuienEnSuOrillaElJuegoNoSeVoltea() {
        let session = partida(CheckersModule.definition)
        session.mirar(a: 1)
        #expect(session.giroDelTurno == 0)
    }

    @Test func elResultadoMiraAQuienGano() {
        let damas = partida(CheckersModule.definition)
        damas.finish(winner: 1)
        #expect(damas.giroDelResultado(acostada: false) == 180)
        #expect(damas.giroDelResultado(acostada: true) == -90)
        let tanques = partida(TanksModule.definition)
        tanques.finish(winner: 1)
        #expect(tanques.giroDelResultado(acostada: true) == 180)
    }

    @Test func todosLosDuelosPorTurnosTienenQuienLosVoltee() {
        // Un duelo nuevo con `.turns` debe usar `giraHacia`; si no, va `.faceToFace`.
        let porTurnos = Set(GameRegistry.duels.filter { $0.seating == .turns }.map(\.id))
        #expect(porTurnos == ["tanques", "darts301", "connectfour"])
    }

    // MARK: Giro de la pantalla

    private func giro() -> Giro { Giro(defaults: UserDefaults(suiteName: "giro-\(UUID().uuidString)")!) }

    @Test func alJugarLaPantallaSeQuedaComoEstaba() {
        let giro = giro()
        #expect(giro.modo == .fijo)
        #expect(giro.permitidas == .all)
        giro.empiezaPartida(en: .landscapeLeft)
        #expect(giro.permitidas == .landscapeLeft)
        giro.girar(desde: .landscapeLeft)
        #expect(giro.permitidas == .portrait)
        giro.terminaPartida()
        #expect(giro.permitidas == .all)
    }

    @Test func elModoElegidoMandaYSeGuarda() {
        let defaults = UserDefaults(suiteName: "giro-\(UUID().uuidString)")!
        let giro = Giro(defaults: defaults)
        giro.modo = .horizontal
        giro.empiezaPartida(en: .portrait)
        #expect(giro.permitidas == .landscapeRight)
        giro.terminaPartida()
        #expect(giro.permitidas == .landscape)
        #expect(Giro(defaults: defaults).modo == .horizontal)
        giro.modo = .automatico
        giro.empiezaPartida(en: .portrait)
        #expect(giro.permitidas == .all)
    }

    @Test func alCerrarYAbrirElDuoLaPartidaSeAcomoda() {
        let giro = giro()
        giro.empiezaPartida(en: .landscapeRight)
        // Se cerró: de pie.
        giro.cambioDePantalla(seCerro: true, seAbrio: false, en: .landscapeRight)
        giro.quedaDePie(en: .landscapeRight)
        #expect(giro.permitidas == .portrait)
        // Se abrió: se suelta para que iOS acomode la pantalla de adentro, y se fija donde quedó.
        giro.cambioDePantalla(seCerro: false, seAbrio: true, en: .portrait)
        #expect(!giro.estaBloqueado)
        giro.vuelveAFijar(en: .landscapeLeft)
        #expect(giro.permitidas == .landscapeLeft)
        // Sin partida no se fija nada.
        giro.terminaPartida()
        giro.cambioDePantalla(seCerro: true, seAbrio: false, en: .landscapeLeft)
        giro.quedaDePie(en: .landscapeLeft)
        giro.vuelveAFijar(en: .portrait)
        #expect(giro.permitidas == .all)
        // "Siempre acostado" manda aunque se cierre.
        giro.modo = .horizontal
        giro.empiezaPartida(en: .landscapeLeft)
        giro.cambioDePantalla(seCerro: true, seAbrio: false, en: .landscapeLeft)
        #expect(giro.permitidas == .landscapeLeft)
    }

    @Test func siElSistemaNoGiraLaAppGiraLoQueFalta() {
        #expect(Giro.diferencia(de: .portrait, a: .landscapeRight) == 90)
        #expect(Giro.diferencia(de: .landscapeRight, a: .portrait) == -90)
        #expect(Giro.diferencia(de: .landscapeLeft, a: .portrait) == 90)
        #expect(Giro.diferencia(de: .portraitUpsideDown, a: .landscapeRight) == -90)
        #expect(Giro.diferencia(de: .portrait, a: .portrait) == 0)
    }

    @Test func laFormaDeLaPantallaCorrigeLaPosicionQueDiceElSistema() {
        // Duo plegado: iOS acuesta la pantalla y sigue diciendo que está de pie.
        #expect(Giro.posicion(.portrait, en: CGSize(width: 678, height: 466)) == .landscapeRight)
        #expect(Giro.posicion(.landscapeLeft, en: CGSize(width: 466, height: 678)) == .portrait)
        // Si coinciden, vale lo que dice el sistema.
        #expect(Giro.posicion(.portrait, en: CGSize(width: 466, height: 678)) == .portrait)
        #expect(Giro.posicion(.portraitUpsideDown, en: CGSize(width: 466, height: 678)) == .portraitUpsideDown)
        #expect(Giro.posicion(.landscapeLeft, en: CGSize(width: 678, height: 466)) == .landscapeLeft)
        #expect(Giro.posicion(.portrait, en: CGSize(width: 500, height: 500)) == .portrait)
    }

    @Test func soloSeGiraLoQueTieneUnArriba() {
        #expect(partida(TanksModule.definition).sePuedeGirar)
        #expect(partida(CheckersModule.definition, bot: true).sePuedeGirar)
        #expect(!partida(CheckersModule.definition).sePuedeGirar)
    }
}
