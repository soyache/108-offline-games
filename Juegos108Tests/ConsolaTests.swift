import CoreGraphics
import Testing
@testable import Juegos108

/// Acomodo y mandos de la consola en los juegos arcade de un jugador.
struct ConsolaTests {
    private func dentro(_ r: CGRect, _ size: CGSize) -> Bool {
        CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5).contains(r)
    }

    // MARK: Acomodo

    @Test func dePieEsDeBolsillo() {
        let size = CGSize(width: 390, height: 780)
        let plan = ConsolaPlan(size: size, fold: nil)
        #expect(plan.forma == .bolsillo)
        // Pantalla arriba; palanca a la izquierda y botones a la derecha, los dos abajo de la pantalla.
        #expect(plan.field.maxY <= plan.pad.minY)
        #expect(plan.pad.maxX <= plan.botones.minX + 0.5)
        #expect(plan.pad.minY == plan.botones.minY)
        #expect(ConsolaPalanca.radio(en: plan.pad.size) >= 55)
        for r in [plan.field, plan.hud, plan.pad, plan.botones] { #expect(dentro(r, size)) }
    }

    @Test func acostadoEsDeMandos() {
        let size = CGSize(width: 844, height: 390)
        let plan = ConsolaPlan(size: size, fold: nil, aspect: 2.0 / 3.0)
        #expect(plan.forma == .mandos)
        // Palanca en el mando izquierdo, botones en el derecho y la cancha en medio.
        #expect(plan.pad.maxX <= plan.field.minX)
        #expect(plan.botones.minX >= plan.field.maxX)
        #expect(plan.hud.minX >= plan.field.maxX)
        #expect(plan.field.height >= size.height - 30)
        #expect(ConsolaPalanca.radio(en: plan.pad.size) >= 55)
        for r in [plan.field, plan.hud, plan.pad, plan.botones] { #expect(dentro(r, size)) }
    }

    @Test func duoComoLibroDejaLaCanchaSobreElPliegue() {
        let size = CGSize(width: 1100, height: 770)
        let pliegue = CGRect(x: 545, y: 0, width: 10, height: 770)
        let plan = ConsolaPlan(size: size, fold: pliegue, aspect: 2.0 / 3.0)
        #expect(plan.forma == .mandos)
        #expect(plan.field.intersects(pliegue))
    }

    @Test func duoComoLaptopPoneControlesAbajoDelPliegue() {
        let size = CGSize(width: 770, height: 1100)
        let pliegue = CGRect(x: 0, y: 545, width: 770, height: 10)
        let plan = ConsolaPlan(size: size, fold: pliegue)
        #expect(plan.forma == .bolsillo)
        #expect(plan.field.maxY <= pliegue.minY)
        #expect(plan.pad.minY >= pliegue.maxY)
        #expect(plan.botones.minY >= pliegue.maxY)
    }

    @Test func dosPalancasVanUnaDeCadaLado() {
        // De pie: media franja cada una, sin encimarse.
        let dePie = ConsolaPlan(size: CGSize(width: 390, height: 780), fold: nil)
        let (izq, der) = dePie.zonasDePalancas
        #expect(abs(izq.width - der.width) < 0.5)
        #expect(izq.maxX <= der.minX + 0.5)
        #expect(izq.union(der) == dePie.controles)
        #expect(ConsolaPalanca.radio(en: izq.size) >= 55)

        // Acostado: una en cada mando, con la cancha en medio.
        let acostado = ConsolaPlan(size: CGSize(width: 844, height: 390), fold: nil)
        let (a, b) = acostado.zonasDePalancas
        #expect(a.maxX <= acostado.field.minX)
        #expect(b.minX >= acostado.field.maxX)
        #expect(ConsolaPalanca.radio(en: b.size) >= 55)
        // A la misma altura, aunque el marcador vaya arriba a la derecha.
        #expect(a.midY == b.midY)
        #expect(a.size == b.size)
    }

    @Test func sinControlesLaCanchaSeQuedaConTodo() {
        // De pie: la pantalla baja hasta el fondo.
        let alta = CGSize(width: 390, height: 780)
        let conControles = ConsolaPlan(size: alta, fold: nil)
        let dePie = ConsolaPlan(size: alta, fold: nil, sinControles: true)
        #expect(dePie.field.maxY > conControles.field.maxY + 150)
        #expect(dePie.field.maxY >= alta.height - 25)
        #expect(dePie.pad.width == 0 && dePie.botones.width == 0)
        #expect(dentro(dePie.field, alta))

        // Acostado: sin mando izquierdo; el marcador sigue a la derecha.
        let ancha = CGSize(width: 844, height: 390)
        let acostado = ConsolaPlan(size: ancha, fold: nil, sinControles: true)
        #expect(acostado.field.minX <= 12)
        #expect(acostado.hud.minX >= acostado.field.maxX)
        #expect(dentro(acostado.field, ancha))

        // Duo como laptop: no hay controles que bajar, la cancha pasa sobre el pliegue.
        let duo = CGSize(width: 770, height: 1100)
        let pliegue = CGRect(x: 0, y: 545, width: 770, height: 10)
        #expect(ConsolaPlan(size: duo, fold: pliegue, sinControles: true).field.intersects(pliegue))
    }

    // MARK: Palanca

    @Test func palancaDaLaDireccionMasEmpujada() {
        let r: CGFloat = 80
        #expect(ConsolaPalanca.direcciones(CGSize(width: 10, height: -8), radio: r).isEmpty)  // zona muerta
        #expect(ConsolaPalanca.direcciones(CGSize(width: 60, height: 20), radio: r) == [.right])
        #expect(ConsolaPalanca.direcciones(CGSize(width: -60, height: 20), radio: r) == [.left])
        #expect(ConsolaPalanca.direcciones(CGSize(width: 20, height: -60), radio: r) == [.up])
        #expect(ConsolaPalanca.direcciones(CGSize(width: 20, height: 60), radio: r) == [.down])
    }

    @Test func palancaNoTiemblaEnLaDiagonal() {
        let r: CGFloat = 80
        // Casi en diagonal se queda con lo que ya llevaba…
        let casi = CGSize(width: 50, height: -55)
        #expect(ConsolaPalanca.direcciones(casi, radio: r, antes: [.right]) == [.right])
        #expect(ConsolaPalanca.direcciones(casi, radio: r, antes: [.up]) == [.up])
        #expect(ConsolaPalanca.direcciones(casi, radio: r) == [.up])
        // …y cambia cuando el otro eje gana con claridad, o al ir al lado contrario.
        #expect(ConsolaPalanca.direcciones(CGSize(width: 30, height: -70), radio: r, antes: [.right]) == [.up])
        #expect(ConsolaPalanca.direcciones(CGSize(width: -60, height: 5), radio: r, antes: [.right]) == [.left])
    }

    @Test func palancaConDiagonalesAprietaDos() {
        let r: CGFloat = 80
        #expect(ConsolaPalanca.direcciones(CGSize(width: -50, height: -50), radio: r, diagonales: true) == [.left, .up])
        #expect(ConsolaPalanca.direcciones(CGSize(width: 70, height: 10), radio: r, diagonales: true) == [.right])
        #expect(ConsolaPalanca.direcciones(CGSize(width: 5, height: 70), radio: r, diagonales: true) == [.down])
        #expect(ConsolaPalanca.direcciones(CGSize(width: 5, height: 5), radio: r, diagonales: true).isEmpty)
    }

    @Test func circuloDePixelesQuedaDentro() {
        let rect = CGRect(x: 0, y: 0, width: 96, height: 96)
        let caja = ConsolaCirculoPixel().path(in: rect).boundingRect
        #expect(rect.insetBy(dx: -0.5, dy: -0.5).contains(caja))
        #expect(caja.width > 80)
    }

    // MARK: Motores con área de deslizar

    @MainActor @Test func ladrillosSeMueveYLanzaDesdeElAreaGrande() {
        let engine = LadrillosEngine(seed: 1)
        let antes = engine.paddleX
        engine.padDrag(by: 0.1)
        #expect(engine.paddleX > antes)
        #expect(engine.ballOnPaddle)
        engine.padTap(x: 0.5)
        #expect(!engine.ballOnPaddle)
    }

    @MainActor @Test func rompecuadrosSeMueveYLanzaDesdeElAreaGrande() {
        let engine = RompecuadrosEngine(seed: 1)
        let antes = engine.paddleX
        engine.padDrag(by: -0.1)
        #expect(engine.paddleX < antes)
        engine.padTap(x: 0.2)
        #expect(!engine.ballOnPaddle)
    }

    @MainActor @Test func carritosVaHaciaElLadoQueTocas() {
        let engine = CarritosEngine(playerColor: .red, seed: 1)
        let carril = engine.targetLane
        engine.padDown(x: 0.9)
        #expect(engine.targetLane == carril + 1)
        engine.padDown(x: 0.1)
        engine.padDown(x: 0.1)
        #expect(engine.targetLane == carril - 1)
    }
}
