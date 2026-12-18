import Foundation
import Testing
@testable import Juegos108

@MainActor
struct RitmoCuboTests {
    // MARK: Ayudas

    /// Corre la física `segundos` en cuadros de 1/60 con el dedo arriba o abajo.
    private func corre(_ f: inout RitmoCuboFisica, en nivel: RitmoCuboNivel, segundos: Double, sosteniendo: Bool = false) -> [RitmoCuboFisica.Evento] {
        var eventos: [RitmoCuboFisica.Evento] = []
        for _ in 0..<Int(segundos * 240) {
            eventos += f.avanza(en: nivel, sosteniendo: sosteniendo, velocidad: 1)
            if f.muerto { break }
        }
        return eventos
    }

    private func nivel(_ piso: String, arriba: [String] = []) -> RitmoCuboNivel {
        let filas = Array(repeating: String(repeating: ".", count: piso.count), count: max(0, 5 - arriba.count)) + arriba + [piso]
        return RitmoCuboNivel(filas: filas)
    }

    private struct Clave: Hashable {
        let cuadro: Int
        let y: Int, vy: Int
        let sosteniendo: Bool, guardado: Bool, enSuelo: Bool
        let usados: Set<Int>
    }

    /// Busca (en profundidad, probando primero no tocar) si hay alguna forma de llegar al final
    /// tocando en cuadros de 1/60 s. Recuerda los estados ya vistos para no repetirlos.
    private func sePuedePasar(_ nivel: RitmoCuboNivel, velocidad: Double) -> Bool {
        let meta = Double(nivel.largo - 2)
        var vistos: Set<Clave> = []
        var pila: [(RitmoCuboFisica, Bool, Int)] = [(RitmoCuboFisica(), false, 0)]
        while let tope = pila.popLast() {
            let (f, antes, cuadro) = tope
            let clave = Clave(cuadro: cuadro, y: Int((f.y * 24).rounded()), vy: Int((f.vy * 1.5).rounded()),
                              sosteniendo: antes, guardado: f.guardado, enSuelo: f.enSuelo, usados: f.usados)
            guard vistos.insert(clave).inserted else { continue }
            // Se apila primero "tocar" para que se pruebe primero "no tocar".
            for dedo in [true, false] {
                var n = f
                if dedo && !antes { n.aprieta() }
                if !dedo { n.suelta() }
                for _ in 0..<4 {
                    n.avanza(en: nivel, sosteniendo: dedo, velocidad: velocidad)
                    if n.muerto { break }
                }
                if n.muerto { continue }
                if n.x >= meta { return true }
                pila.append((n, dedo, cuadro + 1))
            }
        }
        return false
    }

    // MARK: Física

    @Test func unSaltoSubeDosCasillasYPasaTresPicos() {
        let plano = nivel(String(repeating: ".", count: 30))
        var f = RitmoCuboFisica()
        f.aprieta()
        _ = f.avanza(en: plano, sosteniendo: true, velocidad: 1)
        var alto = 0.0
        let x0 = f.x
        for _ in 0..<240 {
            f.avanza(en: plano, sosteniendo: false, velocidad: 1)
            alto = max(alto, f.y)
            if f.enSuelo { break }
        }
        #expect(alto > 2 && alto < 2.4)
        #expect(f.x - x0 > 3.4)
    }

    @Test func tocarUnPicoEsChoque() {
        let n = nivel("....^.....")
        var f = RitmoCuboFisica()
        let eventos = corre(&f, en: n, segundos: 1)
        #expect(f.muerto)
        #expect(eventos.last == .choque)
    }

    @Test func mantenerElDedoSaltaSinParar() {
        let plano = nivel(String(repeating: ".", count: 40))
        var f = RitmoCuboFisica()
        f.aprieta()
        let eventos = corre(&f, en: plano, segundos: 2, sosteniendo: true)
        #expect(eventos.filter { $0 == .salto }.count >= 4)
    }

    @Test func chocarDeFrenteConUnBloqueEsChoqueYCaerEncimaNo() {
        let pared = nivel("....#.....", arriba: ["....#....."])
        var f = RitmoCuboFisica()
        _ = corre(&f, en: pared, segundos: 1)
        #expect(f.muerto)

        let escalon = nivel("....####......")
        var g = RitmoCuboFisica(x: 1)
        g.aprieta()
        _ = g.avanza(en: escalon, sosteniendo: true, velocidad: 1)
        g.suelta()
        _ = corre(&g, en: escalon, segundos: 0.6)
        #expect(!g.muerto)
        #expect(g.y == 1)
        #expect(g.enSuelo)
    }

    @Test func trampolinLanzaMasAltoQueUnSalto() {
        let n = nivel("..=...........")
        var f = RitmoCuboFisica()
        var alto = 0.0
        for _ in 0..<240 {
            f.avanza(en: n, sosteniendo: false, velocidad: 1)
            alto = max(alto, f.y)
        }
        #expect(alto > 4)
        #expect(f.usados.count == 1)
    }

    @Test func laEsferaSoloFuncionaSiTocas() {
        let n = nivel("..............", arriba: ["....o.........", ".............."])
        // Llega a la esfera saltando sin tocar de nuevo: no la usa.
        var sin = RitmoCuboFisica(x: 1)
        sin.aprieta()
        _ = sin.avanza(en: n, sosteniendo: true, velocidad: 1)
        sin.suelta()
        let eventosSin = corre(&sin, en: n, segundos: 0.5)
        #expect(!eventosSin.contains { if case .esfera = $0 { true } else { false } })

        // Tocando otra vez en el aire sobre la esfera, salta de nuevo.
        var con = RitmoCuboFisica(x: 1)
        con.aprieta()
        _ = con.avanza(en: n, sosteniendo: true, velocidad: 1)
        con.suelta()
        con.aprieta()
        var eventos: [RitmoCuboFisica.Evento] = []
        for _ in 0..<120 { eventos += con.avanza(en: n, sosteniendo: true, velocidad: 1) }
        #expect(eventos.contains { if case .esfera = $0 { true } else { false } })
    }

    // MARK: Niveles

    @Test func cadaTramoSePuedePasar() {
        for (nombre, tramo) in RitmoCuboNivel.tramos {
            let filas = tramo.map { "..." + $0 + "...." }
            #expect(sePuedePasar(RitmoCuboNivel(filas: filas), velocidad: RitmoCuboEngine.velocidadMaxima), "Tramo \(nombre)")
        }
    }

    @Test func cadaNivelSePuedePasarALaVelocidadMasAlta() {
        for n in RitmoCuboNivel.todos {
            #expect(sePuedePasar(n, velocidad: RitmoCuboEngine.velocidadMaxima), "Nivel \(n.nombre)")
        }
    }

    @Test func losNivelesTienenBanderasYEstrellas() {
        for n in RitmoCuboNivel.todos {
            #expect(n.banderas.count >= 3)
            #expect(n.estrellas >= 1)
            #expect(n.objetos.allSatisfy { $0.y < RitmoCuboNivel.filas })
        }
    }

    // MARK: Motor

    @Test func sinTocarChocaPierdeVidaYReviveEnLaBandera() {
        let e = RitmoCuboEngine(colorJugador: .red)
        #expect(e.fase == .presentando)
        e.simula(segundos: RitmoCuboEngine.presentacion + 0.1)
        #expect(e.fase == .corriendo)
        // Corre hasta el primer choque (sin tocar choca con el primer pico).
        var cuadros = 0
        while e.fase != .chocando && cuadros < 180 {
            e.update(dt: 1.0 / 60)
            cuadros += 1
        }
        #expect(e.fase == .chocando)
        #expect(e.vidas == RitmoCuboEngine.vidasIniciales - 1)
        #expect(e.score > 0)
        // Revive tras la pausa; al revivir la presentación es corta, así que se mira justo después
        // para no contar un segundo choque.
        e.simula(segundos: RitmoCuboEngine.pausaChoque + 0.1)
        #expect(e.fase == .presentando)
        #expect(e.intentoNivel == 2)
        #expect(e.fisica.x <= 12)
    }

    @Test func avanzarDosVecesLoMismoNoDaPuntosDobles() {
        let e = RitmoCuboEngine(colorJugador: .red)
        e.simula(segundos: RitmoCuboEngine.presentacion + 3)
        let tras1 = e.score
        e.simula(segundos: RitmoCuboEngine.pausaChoque + RitmoCuboEngine.presentacion + 3)
        #expect(e.score == tras1)
    }

    @Test func sinVidasSeAcaba() {
        let e = RitmoCuboEngine(colorJugador: .red)
        for _ in 0..<RitmoCuboEngine.vidasIniciales {
            e.simula(segundos: RitmoCuboEngine.presentacion + RitmoCuboEngine.pausaChoque + 3)
        }
        #expect(e.isOver)
        #expect(e.fase == .fin)
    }

    @Test func dosDedosEncimadosNoSueltanAntesDeTiempo() {
        let e = RitmoCuboEngine(colorJugador: .red)
        e.press(.action)
        e.press(.action)
        e.release(.action)
        #expect(e.sosteniendo)
        e.release(.action)
        #expect(!e.sosteniendo)
    }

    @Test func tocarDentroYFueraDeLaCanchaCuentaComoUnSoloDedo() {
        let e = RitmoCuboEngine(colorJugador: .red)
        e.fieldAim(x: 0.5, touching: true)
        e.fieldAim(x: 0.6, touching: true)
        e.press(.action)
        e.release(.action)
        #expect(e.sosteniendo)
        e.fieldAim(x: 0.6, touching: false)
        #expect(!e.sosteniendo)
    }

    @Test func dePieLaCanchaCreceHaciaArribaYElPisoBaja() {
        #expect(RitmoCuboEngine.alto(para: CGSize(width: 800, height: 400)) == RitmoCuboEngine.altoMinimo)
        let alto = RitmoCuboEngine.alto(para: CGSize(width: 360, height: 600))
        #expect(alto > 700 && alto <= RitmoCuboEngine.altoMaximo)
        let e = RitmoCuboEngine(colorJugador: .red)
        e.ajusta(alto: alto)
        #expect(e.fieldSize == CGSize(width: 480, height: alto))
        #expect(e.punto(x: e.fisica.x, y: 0).y == alto - 60)
    }
}
