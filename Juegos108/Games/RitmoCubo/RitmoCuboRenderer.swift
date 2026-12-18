import SwiftUI

/// Dibujo de Ritmo Cubo en la cancha (480 de ancho, 360 o más de alto): fondo que late, piso, obstáculos y el cubo.
@MainActor
struct RitmoCuboRenderer {
    let engine: RitmoCuboEngine

    private var c: CGFloat { RitmoCuboEngine.casilla }
    private var nivel: RitmoCuboNivel { engine.nivel }
    private var piso: CGFloat { engine.piso }
    /// Arriba de la zona de juego (en la cancha más baja, el borde de arriba).
    private var tope: CGFloat { engine.piso - 300 }

    /// Pulso del fondo, como un bombo a 128 golpes por minuto (0…1).
    private var pulso: Double {
        let t = (engine.tiempo * 128 / 60).truncatingRemainder(dividingBy: 1)
        return max(0, 1 - t * 3)
    }

    // MARK: Figuras

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
        if tope > 0 {
            // De pie sobra cielo: estrellas que pasan lento.
            SoloArcadeDraw.starfield(ctx, size: CGSize(width: size.width, height: tope + 60), count: Int(tope / 8),
                                     seed: 7, time: engine.tiempo)
        }
        drawFondo(ctx, size: size)
        drawPiso(ctx, size: size)
        drawObjetos(ctx, size: size)
        drawBanderas(ctx)
        drawMeta(ctx, size: size)
        if engine.fase != .chocando && engine.fase != .fin {
            drawEstela(ctx)
            drawCubo(ctx)
        }
        drawBarra(ctx, size: size)
    }

    /// Cuadros grandes que se mueven lento (lejos) y laten con el ritmo.
    private func drawFondo(_ ctx: GraphicsContext, size: CGSize) {
        let lado: CGFloat = 90
        let corrido = CGFloat(engine.camara) * c * 0.25
        let inicio = -(corrido.truncatingRemainder(dividingBy: lado))
        let color = pulso > 0.5 ? nivel.colorOscuro.opacity(1) : nivel.colorOscuro.opacity(0.6)
        var x = inicio - lado
        var columna = Int((corrido / lado).rounded(.down)) - 1
        while x < size.width {
            for fila in 0..<4 {
                // Patrón fijo por columna para que no parpadee.
                if (columna * 7 + fila * 3) % 5 == 0 {
                    let r = CGRect(x: x + 6, y: tope + CGFloat(fila) * lado - 20, width: lado - 12, height: lado - 12)
                    ctx.stroke(Path(r), with: .color(color), lineWidth: 3)
                }
            }
            x += lado
            columna += 1
        }
        // Líneas del horizonte que laten.
        for k in 1...3 {
            let y = piso - CGFloat(k) * 12 * CGFloat(1 + pulso * 0.4)
            ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 2)), with: .color(nivel.colorOscuro))
        }
    }

    private func drawPiso(_ ctx: GraphicsContext, size: CGSize) {
        ctx.fill(Path(CGRect(x: 0, y: piso, width: size.width, height: size.height - piso)), with: .color(nivel.colorOscuro))
        // Losas que corren con el cubo.
        let corrido = CGFloat(engine.camara) * c
        var x = -(corrido.truncatingRemainder(dividingBy: c * 2))
        while x < size.width {
            ctx.fill(Path(CGRect(x: x + 4, y: piso + 10, width: c * 2 - 8, height: c - 14)), with: .color(.black.opacity(0.45)))
            x += c * 2
        }
        ctx.fill(Path(CGRect(x: 0, y: piso, width: size.width, height: 4)), with: .color(nivel.color))
    }

    private func drawObjetos(_ ctx: GraphicsContext, size: CGSize) {
        let desde = Int(engine.camara.rounded(.down)) - 1
        let hasta = desde + Int(size.width / c) + 3
        for i in nivel.cerca(desde: desde, hasta: hasta) {
            let o = nivel.objetos[i]
            let r = CGRect(origin: engine.punto(x: Double(o.x), y: Double(o.y + 1)), size: CGSize(width: c, height: c))
            switch o.tipo {
            case .bloque: drawBloque(ctx, r)
            case .pico: drawPico(ctx, r, arriba: true)
            case .picoColgado: drawPico(ctx, r, arriba: false)
            case .trampolin: drawTrampolin(ctx, r, usado: engine.fisica.usados.contains(i))
            case .esfera: drawEsfera(ctx, r, usada: engine.fisica.usados.contains(i))
            case .estrella:
                if !engine.estrellasTomadas.contains(i) { drawEstrella(ctx, r) }
            }
        }
    }

    private func drawBloque(_ ctx: GraphicsContext, _ r: CGRect) {
        ctx.fill(Path(r), with: .color(.black))
        ctx.stroke(Path(r.insetBy(dx: 1.5, dy: 1.5)), with: .color(nivel.color), lineWidth: 3)
        ctx.stroke(Path(r.insetBy(dx: 9, dy: 9)), with: .color(nivel.colorOscuro), lineWidth: 3)
    }

    private func drawPico(_ ctx: GraphicsContext, _ r: CGRect, arriba: Bool) {
        func triangulo(_ m: CGFloat) -> Path {
            var p = Path()
            if arriba {
                p.move(to: CGPoint(x: r.minX + m, y: r.maxY))
                p.addLine(to: CGPoint(x: r.midX, y: r.minY + m * 1.6))
                p.addLine(to: CGPoint(x: r.maxX - m, y: r.maxY))
            } else {
                p.move(to: CGPoint(x: r.minX + m, y: r.minY))
                p.addLine(to: CGPoint(x: r.midX, y: r.maxY - m * 1.6))
                p.addLine(to: CGPoint(x: r.maxX - m, y: r.minY))
            }
            p.closeSubpath()
            return p
        }
        ctx.fill(triangulo(1), with: .color(.white))
        ctx.fill(triangulo(6), with: .color(.black))
        ctx.fill(triangulo(11), with: .color(Arcade.red))
    }

    private func drawTrampolin(_ ctx: GraphicsContext, _ r: CGRect, usado: Bool) {
        let losa = CGRect(x: r.minX + 2, y: r.maxY - 8, width: r.width - 4, height: 8)
        ctx.fill(Path(losa), with: .color(usado ? Arcade.orange : Arcade.yellow))
        // Flechas hacia arriba.
        let brillo = pulso > 0.5 || usado
        for k in 0..<2 {
            let y = losa.minY - 6 - CGFloat(k) * 8
            var p = Path()
            p.move(to: CGPoint(x: r.midX - 7, y: y + 5))
            p.addLine(to: CGPoint(x: r.midX, y: y))
            p.addLine(to: CGPoint(x: r.midX + 7, y: y + 5))
            ctx.stroke(p, with: .color(brillo ? Arcade.yellow : Arcade.orange), lineWidth: 3)
        }
    }

    /// Esfera de salto: un rombo amarillo que late (se usa tocando cuando el cubo pasa encima).
    private func drawEsfera(_ ctx: GraphicsContext, _ r: CGRect, usada: Bool) {
        let radio = (usada ? 8 : 11) + CGFloat(pulso) * 3
        func rombo(_ m: CGFloat) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.midX, y: r.midY - m))
            p.addLine(to: CGPoint(x: r.midX + m, y: r.midY))
            p.addLine(to: CGPoint(x: r.midX, y: r.midY + m))
            p.addLine(to: CGPoint(x: r.midX - m, y: r.midY))
            p.closeSubpath()
            return p
        }
        ctx.stroke(rombo(radio + 4), with: .color(usada ? Arcade.darkGray : Arcade.yellow), lineWidth: 3)
        ctx.fill(rombo(radio - 3), with: .color(usada ? Arcade.darkGray : .white))
    }

    private func drawEstrella(_ ctx: GraphicsContext, _ r: CGRect) {
        let path = SoloArcadeDraw.star(center: CGPoint(x: r.midX, y: r.midY), outer: 12, inner: 5, rotation: engine.tiempo * 2)
        ctx.fill(path, with: .color(Arcade.yellow))
    }

    private func drawBanderas(_ ctx: GraphicsContext) {
        for columna in nivel.banderas {
            let base = engine.punto(x: Double(columna) + 0.5, y: 0)
            guard base.x > -30, base.x < 520 else { continue }
            let tomada = engine.bandera >= columna
            let color = tomada ? Arcade.green : Arcade.gray
            ctx.fill(Path(CGRect(x: base.x - 2, y: base.y - c * 2.4, width: 4, height: c * 2.4)), with: .color(color))
            var tela = Path()
            tela.move(to: CGPoint(x: base.x + 2, y: base.y - c * 2.4))
            tela.addLine(to: CGPoint(x: base.x + 22, y: base.y - c * 2.1))
            tela.addLine(to: CGPoint(x: base.x + 2, y: base.y - c * 1.8))
            tela.closeSubpath()
            ctx.fill(tela, with: .color(color))
        }
    }

    /// Meta: una columna a cuadros.
    private func drawMeta(_ ctx: GraphicsContext, size: CGSize) {
        let x = engine.punto(x: Double(nivel.largo - RitmoCuboNivel.final), y: 0).x
        guard x < size.width + 20 else { return }
        let lado: CGFloat = 10
        var fila = 0
        var y = piso - lado
        while y > tope {
            for k in 0..<2 where (fila + k).isMultiple(of: 2) {
                ctx.fill(Path(CGRect(x: x + CGFloat(k) * lado, y: y, width: lado, height: lado)), with: .color(.white))
            }
            y -= lado
            fila += 1
        }
    }

    private func drawEstela(_ ctx: GraphicsContext) {
        for (k, p) in engine.estela.enumerated() {
            let q = engine.punto(x: Double(p.x) + 0.5, y: Double(p.y) + 0.5)
            let lado = CGFloat(4 + k * 2)
            ctx.fill(Path(CGRect(x: q.x - lado / 2, y: q.y - lado / 2, width: lado, height: lado)),
                     with: .color(engine.colorJugador.opacity(0.25 + Double(k) * 0.08)))
        }
    }

    /// El cubo: color del jugador, cara cuadrada y gira en el aire.
    private func drawCubo(_ ctx: GraphicsContext) {
        let centro = engine.punto(x: engine.fisica.x + 0.5, y: engine.fisica.y + 0.5)
        var g = ctx
        g.translateBy(x: centro.x, y: centro.y)
        g.rotate(by: .degrees(engine.giro))
        let mitad = c / 2
        let r = CGRect(x: -mitad, y: -mitad, width: c, height: c)
        g.fill(Path(r), with: .color(engine.colorJugador))
        g.stroke(Path(r.insetBy(dx: 1.5, dy: 1.5)), with: .color(.white), lineWidth: 3)
        g.fill(Path(r.insetBy(dx: 7, dy: 7)), with: .color(.black))
        // Ojos y boca.
        g.fill(Path(CGRect(x: -6, y: -5, width: 4, height: 4)), with: .color(engine.colorJugador))
        g.fill(Path(CGRect(x: 2, y: -5, width: 4, height: 4)), with: .color(engine.colorJugador))
        g.fill(Path(CGRect(x: -5, y: 2, width: 10, height: 3)), with: .color(.white))
    }

    /// Barra de avance arriba.
    private func drawBarra(_ ctx: GraphicsContext, size: CGSize) {
        let marco = CGRect(x: size.width / 2 - 120, y: tope + 10, width: 240, height: 10)
        ctx.fill(Path(marco), with: .color(.black))
        ctx.stroke(Path(marco), with: .color(.white), lineWidth: 2)
        let lleno = CGRect(x: marco.minX + 3, y: marco.minY + 3, width: (marco.width - 6) * CGFloat(engine.avance), height: marco.height - 6)
        ctx.fill(Path(lleno), with: .color(nivel.color))
    }

    // MARK: Textos

    func drawText(_ ctx: GraphicsContext, size: CGSize) {
        ctx.arcadeText("\(Int(engine.avance * 100))%", size: 13, color: .white, at: CGPoint(x: size.width / 2 + 136, y: tope + 15), anchor: .leading)

        for l in engine.letreros where engine.tiempo >= l.nace {
            let edad = engine.tiempo - l.nace
            let q = engine.punto(x: l.x, y: l.y + edad * 1.2)
            ctx.arcadeText(l.texto, size: 17, color: l.color, at: q)
        }

        let medio = CGPoint(x: size.width / 2, y: tope + 120)
        switch engine.fase {
        case .presentando:
            if engine.intentoNivel == 1 {
                SoloArcadeDraw.banner(ctx, at: medio, title: "NIVEL \(engine.nivel.numero) · \(engine.nivel.nombre)",
                                      subtitle: engine.vuelta > 1 ? "VUELTA \(engine.vuelta) · MÁS RÁPIDO" : nil, size: 26, color: engine.nivel.color)
            } else {
                SoloArcadeDraw.banner(ctx, at: medio, title: "INTENTO \(engine.intentoNivel)", size: 24, color: .white)
            }
        case .chocando:
            SoloArcadeDraw.banner(ctx, at: medio, title: "¡CHOCASTE!", subtitle: vidasTexto, size: 27, color: Arcade.red)
        case .nivelSuperado:
            SoloArcadeDraw.banner(ctx, at: medio, title: "¡NIVEL SUPERADO!", subtitle: "\(engine.score) PUNTOS", size: 26, color: Arcade.green)
        case .fin:
            SoloArcadeDraw.banner(ctx, at: medio, title: "FIN DEL JUEGO", subtitle: "\(engine.score) PUNTOS", size: 27, color: Arcade.red)
        case .corriendo:
            if !engine.yaSalto && engine.nivel.numero == 1 && engine.vuelta == 1 && Int(engine.tiempo * 2.5).isMultiple(of: 2) {
                ctx.arcadeText("TOCA DONDE SEA PARA SALTAR", size: 17, color: Arcade.yellow, at: CGPoint(x: size.width / 2, y: tope + 66))
                ctx.arcadeText("MANTÉN Y SALTA SIN PARAR", size: 13, color: .white, at: CGPoint(x: size.width / 2, y: tope + 90))
            }
        }
    }

    private var vidasTexto: String {
        engine.vidas == 1 ? "TE QUEDA 1 VIDA" : "TE QUEDAN \(engine.vidas) VIDAS"
    }
}
