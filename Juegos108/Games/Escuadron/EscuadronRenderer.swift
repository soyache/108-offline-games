import SwiftUI

/// Dibuja la batalla en estilo Arcade 80: espacio negro con estrellas cuadradas, un planeta de
/// franjas, naves de colores planos, balas, explosiones de bloques y los mandos de cada jugador.
@MainActor
struct EscuadronRenderer {
    let engine: EscuadronEngine
    let layout: EscuadronLayout
    let input: EscuadronInput

    private var arena: CGRect { layout.arena }
    private var scale: CGFloat { max(0.01, min(arena.width, arena.height) / 640) }
    var worldSize: CGSize { CGSize(width: arena.width / scale, height: arena.height / scale) }

    /// Cancha: fondo, naves, balas y explosiones.
    func drawWorld(_ ctx: GraphicsContext) {
        guard arena.width > 0, arena.height > 0 else { return }
        if let console = layout.console { ctx.fill(Path(console), with: .color(.black)) }

        var a = ctx
        a.clip(to: Path(arena))
        drawSpace(a)

        var w = a
        w.translateBy(x: arena.minX, y: arena.minY)
        w.scaleBy(x: scale, y: scale)
        drawParticles(w, rings: true)
        drawBullets(w)
        for i in engine.ships.indices where engine.ships[i].alive {
            forEachWrap(engine.ships[i].pos, margin: 40) { p in drawShip(w, i, at: p) }
        }
        drawParticles(w, rings: false)
    }

    /// Letreros, nombres y mandos (nítidos, sin pixelar).
    func drawHUD(_ ctx: GraphicsContext) {
        guard arena.width > 0, arena.height > 0 else { return }
        if let console = layout.console { drawConsole(ctx, console) }
        var a = ctx
        a.clip(to: Path(arena))
        drawLabels(a)
        drawRoster(ctx)
        drawMessages(ctx)
        for pad in layout.pads { drawPad(ctx, pad) }
        drawCountdownAndEnd(ctx)
    }

    private func text(_ s: String, _ size: CGFloat, _ color: Color) -> Text {
        Text(verbatim: s.uppercased()).font(Retro.font(size)).foregroundColor(color)
    }

    // MARK: Fondo

    private func drawSpace(_ ctx: GraphicsContext) {
        ctx.fill(Path(arena), with: .color(.black))

        // Estrellas cuadradas en dos capas que se desplazan despacio.
        for layer in 0..<2 {
            var rng = SoloArcadeRandom(seed: layer == 0 ? 21 : 88)
            let count = layer == 0 ? 70 : 34
            let speed = layer == 0 ? 5.0 : 13.0
            for _ in 0..<count {
                let x = CGFloat.random(in: 0...arena.width, using: &rng)
                var y = CGFloat.random(in: 0...arena.height, using: &rng) + CGFloat(engine.time * speed)
                y = y.truncatingRemainder(dividingBy: max(1, arena.height))
                let twinkle = Int(engine.time * 2 + Double(x)) % 7 == 0
                let size: CGFloat = layer == 0 ? 2 : 3
                let color: Color = twinkle ? Retro.cyan : (layer == 0 ? Retro.gray : .white)
                ctx.fill(Retro.square(CGPoint(x: arena.minX + x, y: arena.minY + y), size), with: .color(color))
            }
        }

        // Planeta de franjas con anillo.
        let pr = min(arena.width, arena.height) * 0.13
        let pc = CGPoint(x: arena.maxX - pr * 1.3, y: arena.minY + arena.height * 0.3)
        var ring = Path()
        ring.addEllipse(in: CGRect(x: pc.x - pr * 1.9, y: pc.y - pr * 0.42, width: pr * 3.8, height: pr * 0.84))
        ctx.stroke(ring, with: .color(Retro.orange), lineWidth: pr * 0.1)
        var planet = ctx
        let disk = Path(ellipseIn: CGRect(x: pc.x - pr, y: pc.y - pr, width: pr * 2, height: pr * 2))
        planet.clip(to: disk)
        planet.fill(disk, with: .color(Retro.magenta))
        let bands: [Color] = [Retro.magenta, Color(hex: 0xC0279F), Retro.darkRed, Color(hex: 0xC0279F), Retro.darkRed, Color(hex: 0x3A0030)]
        for (k, c) in bands.enumerated() {
            planet.fill(Path(CGRect(x: pc.x - pr, y: pc.y - pr + CGFloat(k) * pr / 3, width: pr * 2, height: pr / 3 + 1)), with: .color(c))
        }
        planet.fill(Path(CGRect(x: pc.x - pr * 0.6, y: pc.y - pr * 0.75, width: pr * 0.3, height: pr * 0.2)), with: .color(.white.opacity(0.8)))
        // Parte del anillo que pasa por delante.
        var front = ctx
        front.clip(to: Path(CGRect(x: pc.x - pr * 2, y: pc.y + 1, width: pr * 4, height: pr)))
        front.stroke(ring, with: .color(Retro.yellow), lineWidth: pr * 0.1)
    }

    // MARK: Naves

    private func forEachWrap(_ p: CGPoint, margin: CGFloat, _ body: (CGPoint) -> Void) {
        let W = worldSize.width, H = worldSize.height
        let xs: [CGFloat] = [0] + (p.x < margin ? [W] : []) + (p.x > W - margin ? [-W] : [])
        let ys: [CGFloat] = [0] + (p.y < margin ? [H] : []) + (p.y > H - margin ? [-H] : [])
        for dx in xs { for dy in ys { body(CGPoint(x: p.x + dx, y: p.y + dy)) } }
    }

    private func drawShip(_ ctx: GraphicsContext, _ i: Int, at p: CGPoint) {
        let s = engine.ships[i]
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        c.rotate(by: .radians(s.angle))

        // Llama del motor: dos triángulos que parpadean.
        if s.thrust > 0.1 {
            let long = Int(engine.time * 24 + Double(i)) % 2 == 0
            let len = (10 + 14 * s.thrust) * (long ? 1 : 0.6)
            var outer = Path()
            outer.move(to: CGPoint(x: -10, y: -6)); outer.addLine(to: CGPoint(x: -10 - len, y: 0)); outer.addLine(to: CGPoint(x: -10, y: 6)); outer.closeSubpath()
            c.fill(outer, with: .color(Retro.orange))
            var inner = Path()
            inner.move(to: CGPoint(x: -10, y: -3)); inner.addLine(to: CGPoint(x: -10 - len * 0.55, y: 0)); inner.addLine(to: CGPoint(x: -10, y: 3)); inner.closeSubpath()
            c.fill(inner, with: .color(Retro.yellow))
        }

        var hull = Path()
        hull.move(to: CGPoint(x: 24, y: 0))
        hull.addLine(to: CGPoint(x: 4, y: -6))
        hull.addLine(to: CGPoint(x: -6, y: -17))
        hull.addLine(to: CGPoint(x: -14, y: -16))
        hull.addLine(to: CGPoint(x: -9, y: -5))
        hull.addLine(to: CGPoint(x: -13, y: 0))
        hull.addLine(to: CGPoint(x: -9, y: 5))
        hull.addLine(to: CGPoint(x: -14, y: 16))
        hull.addLine(to: CGPoint(x: -6, y: 17))
        hull.addLine(to: CGPoint(x: 4, y: 6))
        hull.closeSubpath()

        c.fill(hull, with: .color(s.hitFlash > 0 ? .white : s.color))
        // Ala derecha en sombra (volumen con colores planos).
        var shade = c
        shade.clip(to: Path(CGRect(x: -20, y: 0, width: 50, height: 20)))
        shade.fill(hull, with: .color(.black.opacity(0.35)))
        c.stroke(hull, with: .color(.white), lineWidth: 1.5)
        // Cabina y luces.
        c.fill(Path(CGRect(x: 3, y: -3, width: 10, height: 6)), with: .color(Retro.cyan))
        c.fill(Path(CGRect(x: 9, y: -3, width: 3, height: 2)), with: .color(.white))
        c.fill(Path(CGRect(x: -12, y: -16, width: 3, height: 3)), with: .color(Retro.red))
        c.fill(Path(CGRect(x: -12, y: 13, width: 3, height: 3)), with: .color(Retro.green))

        if s.shield > 0 && Int(engine.time * 8) % 2 == 0 {
            ctx.stroke(Path(CGRect(x: p.x - 26, y: p.y - 26, width: 52, height: 52)), with: .color(s.color), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }

        // Vida en bloques.
        let pipW: CGFloat = 7, gap: CGFloat = 3
        let total = CGFloat(EscuadronEngine.maxHP) * pipW + CGFloat(EscuadronEngine.maxHP - 1) * gap
        for k in 0..<EscuadronEngine.maxHP {
            let r = CGRect(x: p.x - total / 2 + CGFloat(k) * (pipW + gap), y: p.y + 26, width: pipW, height: 4)
            ctx.fill(Path(r), with: .color(k < s.hp ? s.color : Retro.darkGray))
        }
    }

    private func drawLabels(_ ctx: GraphicsContext) {
        for s in engine.ships where s.alive {
            let p = CGPoint(x: arena.minX + s.pos.x * scale, y: arena.minY + s.pos.y * scale - 32 * scale - 8)
            ctx.draw(text(s.name, 13, s.color), at: p)
        }
    }

    private func drawBullets(_ ctx: GraphicsContext) {
        for b in engine.bullets {
            let color = engine.ships[b.owner].color
            let speed = max(1, hypot(b.vel.dx, b.vel.dy))
            let ux = b.vel.dx / speed, uy = b.vel.dy / speed
            for k in 0..<3 {
                let q = CGPoint(x: b.pos.x - ux * CGFloat(k) * 6, y: b.pos.y - uy * CGFloat(k) * 6)
                ctx.fill(Retro.square(q, k == 0 ? 6 : 4), with: .color(k == 0 ? .white : color))
            }
        }
    }

    private func drawParticles(_ ctx: GraphicsContext, rings: Bool) {
        for p in engine.particles where p.ring == rings {
            let t = 1 - p.life / p.maxLife
            if p.ring {
                let r = p.size * CGFloat(0.2 + t)
                let color: Color = t < 0.3 ? .white : (t < 0.6 ? Retro.yellow : p.color)
                ctx.stroke(Path(CGRect(x: p.pos.x - r, y: p.pos.y - r, width: r * 2, height: r * 2)), with: .color(color), lineWidth: 5 * CGFloat(1 - t) + 1)
            } else {
                let size = p.size * 2 * CGFloat(1 - t * 0.5)
                let color: Color = t < 0.25 ? .white : p.color
                ctx.fill(Retro.square(p.pos, size), with: .color(color))
            }
        }
    }

    // MARK: Interfaz

    private var portrait: Bool { arena.height >= arena.width }

    /// Las 5 naves con su vida, en una tira al centro de un borde libre.
    private func drawRoster(_ ctx: GraphicsContext) {
        let itemW: CGFloat = portrait ? 52 : 44
        let total = itemW * CGFloat(engine.ships.count)
        let twoHumans = layout.pads.count == 2
        let y: CGFloat
        if twoHumans && portrait {
            y = arena.midY - 40
        } else if twoHumans {
            y = arena.maxY - 26
        } else {
            y = arena.minY + 26
        }
        // Acostado, arriba al centro está el botón de salir: la tira va en la esquina, sobre la palanca.
        let corner = !twoHumans && !portrait ? layout.pads.first.map { $0.stick.x - $0.stickRadius } : nil
        let rect = CGRect(x: corner ?? (arena.midX - total / 2 - 6), y: y - 15, width: total + 12, height: 30)
        Retro.panel(ctx, rect, border: Retro.blue)
        for (k, s) in engine.ships.enumerated() {
            let cx = rect.minX + 6 + itemW * (CGFloat(k) + 0.5)
            var icon = Path()
            icon.move(to: CGPoint(x: cx - 14, y: y - 6)); icon.addLine(to: CGPoint(x: cx - 3, y: y)); icon.addLine(to: CGPoint(x: cx - 14, y: y + 6)); icon.closeSubpath()
            ctx.fill(icon, with: .color(s.alive ? s.color : Retro.darkGray))
            ctx.draw(s.alive ? text("\(s.hp)", 17, .white) : text("X", 17, Retro.red), at: CGPoint(x: cx + 7, y: y))
        }
    }

    private func drawMessages(_ ctx: GraphicsContext) {
        var y = arena.midY + (layout.pads.count == 2 && portrait ? -8 : -arena.height * 0.28)
        for m in engine.messages.suffix(3) {
            let age = engine.time - m.time
            if age > 2 && Int(engine.time * 8) % 2 == 0 { y += 18; continue }
            ctx.draw(text(m.text, 13, m.color), at: CGPoint(x: arena.midX, y: y))
            y += 18
        }
    }

    private func drawPad(_ ctx: GraphicsContext, _ pad: EscuadronPad) {
        let ship = engine.ships.first { $0.controller == .human(seat: pad.seat) }
        let color = ship?.color ?? .white
        let dead = !(ship?.alive ?? true)
        var c = ctx
        if dead { c.opacity = 0.35 }

        // Palanca: marco cuadrado y perilla.
        let r = pad.stickRadius
        let base = CGRect(x: pad.stick.x - r, y: pad.stick.y - r, width: r * 2, height: r * 2)
        c.fill(Path(base), with: .color(.black.opacity(0.6)))
        c.stroke(Path(base.insetBy(dx: 1.5, dy: 1.5)), with: .color(color), lineWidth: 3)
        var cross = Path()
        cross.move(to: CGPoint(x: base.midX, y: base.minY + 8)); cross.addLine(to: CGPoint(x: base.midX, y: base.maxY - 8))
        cross.move(to: CGPoint(x: base.minX + 8, y: base.midY)); cross.addLine(to: CGPoint(x: base.maxX - 8, y: base.midY))
        c.stroke(cross, with: .color(Retro.darkGray), lineWidth: 2)
        let v = input.knobs[pad.seat] ?? .zero
        let kr = r * 0.42
        let k = CGPoint(x: pad.stick.x + v.dx * r * 0.58, y: pad.stick.y + v.dy * r * 0.58)
        c.fill(Path(CGRect(x: k.x - kr + 3, y: k.y - kr + 3, width: kr * 2, height: kr * 2)), with: .color(Retro.darkBlue))
        c.fill(Path(CGRect(x: k.x - kr, y: k.y - kr, width: kr * 2, height: kr * 2)), with: .color(color))

        // Disparo: bloque rojo con canto que se hunde.
        let fr = pad.fireRadius
        let on = input.firing.contains(pad.seat)
        let fireRect = CGRect(x: pad.fire.x - fr, y: pad.fire.y - fr, width: fr * 2, height: fr * 2)
        let shift: CGFloat = 4
        let edgeOffset = CGSize(width: shift * CGFloat(cos(pad.rotation) - sin(pad.rotation)), height: shift * CGFloat(sin(pad.rotation) + cos(pad.rotation)))
        let edge = fireRect.offsetBy(dx: edgeOffset.width, dy: edgeOffset.height)
        c.fill(Path(edge), with: .color(Retro.darkRed))
        let face = on ? edge : fireRect
        c.fill(Path(face), with: .color(on ? Retro.yellow : Retro.red))

        var label = c
        label.translateBy(x: face.midX, y: face.midY)
        label.rotate(by: .radians(pad.rotation))
        label.draw(text("Fuego", 17, .black), at: .zero)
        if let ship {
            var name = c
            name.translateBy(x: pad.stick.x, y: pad.stick.y)
            name.rotate(by: .radians(pad.rotation))
            name.draw(text(dead ? "X \(ship.name)" : ship.name, 13, color), at: CGPoint(x: 0, y: -r - 12))
        }
    }

    private func drawConsole(_ ctx: GraphicsContext, _ rect: CGRect) {
        let frame = rect.insetBy(dx: 8, dy: 8)
        Retro.panel(ctx, frame, border: Retro.blue, lineWidth: 3)
        ctx.draw(text("Escuadrón 5", 17, Retro.blue), at: CGPoint(x: frame.midX, y: frame.minY + 16))
    }

    private func drawCountdownAndEnd(_ ctx: GraphicsContext) {
        let center = CGPoint(x: arena.midX, y: arena.midY)
        let rotations: [Double] = layout.pads.count == 2 ? layout.pads.map(\.rotation) : [0]
        func banner(_ title: String, _ color: Color, _ subtitle: String? = nil) {
            for (k, rot) in rotations.enumerated() {
                var c = ctx
                let offset: CGFloat = rotations.count == 2 && portrait ? (k == 0 ? 70 : -70) : 0
                let offsetX: CGFloat = rotations.count == 2 && !portrait ? (k == 0 ? -90 : 90) : 0
                c.translateBy(x: center.x + offsetX, y: center.y + offset)
                c.rotate(by: .radians(rot))
                c.draw(text(title, 33, Retro.red), at: CGPoint(x: 3, y: 3))
                c.draw(text(title, 33, color), at: .zero)
                if let subtitle {
                    c.draw(text(subtitle, 17, Retro.cyan), at: CGPoint(x: 0, y: 30))
                }
            }
        }
        if engine.isCountingDown {
            let left = EscuadronEngine.countdown - engine.time
            let n = Int(ceil(left / (EscuadronEngine.countdown / 3)))
            banner(n > 0 ? "\(n)" : "¡Fuego!", Retro.yellow, "Derriba a las otras 4 naves")
        } else if engine.time - EscuadronEngine.countdown < 0.6 {
            banner("¡Fuego!", Retro.yellow)
        }
        if let w = engine.winnerShip {
            let s = engine.ships[w]
            banner("¡Gana \(s.name)!", s.color)
        }
    }
}
