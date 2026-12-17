import CoreGraphics
import Testing
@testable import Juegos108

/// Acomodo de los controles de consola en los juegos arcade de un jugador.
struct ConsolaTests {
    private func dentro(_ r: CGRect, _ size: CGSize) -> Bool {
        CGRect(origin: .zero, size: size).insetBy(dx: -0.5, dy: -0.5).contains(r)
    }

    @Test func dePieEsDeBolsillo() {
        let size = CGSize(width: 390, height: 780)
        let plan = ConsolaPlan(size: size, fold: nil)
        #expect(plan.forma == .bolsillo)
        // Pantalla arriba; cruceta a la izquierda y botones a la derecha, los dos abajo de la pantalla.
        #expect(plan.field.maxY <= plan.pad.minY)
        #expect(plan.pad.maxX <= plan.botones.minX + 0.5)
        #expect(plan.pad.minY == plan.botones.minY)
        #expect(plan.tamanoCruceta >= 120)
        for r in [plan.field, plan.hud, plan.pad, plan.botones] { #expect(dentro(r, size)) }
    }

    @Test func acostadoEsDeMandos() {
        let size = CGSize(width: 844, height: 390)
        let plan = ConsolaPlan(size: size, fold: nil, aspect: 2.0 / 3.0)
        #expect(plan.forma == .mandos)
        // Cruceta en el mando izquierdo, botones en el derecho y la cancha en medio.
        #expect(plan.pad.maxX <= plan.field.minX)
        #expect(plan.botones.minX >= plan.field.maxX)
        #expect(plan.hud.minX >= plan.field.maxX)
        #expect(plan.field.height >= size.height - 30)
        #expect(plan.tamanoCruceta >= 120)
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

    @Test func circuloDePixelesQuedaDentro() {
        let rect = CGRect(x: 0, y: 0, width: 96, height: 96)
        let caja = ConsolaCirculoPixel().path(in: rect).boundingRect
        #expect(rect.insetBy(dx: -0.5, dy: -0.5).contains(caja))
        #expect(caja.width > 80)
    }
}
