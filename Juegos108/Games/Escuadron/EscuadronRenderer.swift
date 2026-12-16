import SwiftUI

/// Dibuja el espacio (nebulosas, estrellas y un planeta), las naves con su estela, las balas,
/// las explosiones y los mandos de cada jugador.
@MainActor
struct EscuadronRenderer {
    let engine: EscuadronEngine
    let layout: EscuadronLayout
    let input: EscuadronInput

    private var arena: CGRect { layout.arena }
    private var scale: CGFloat { max(0.01, min(arena.width, arena.height) / 640) }
    var worldSize: CGSize { CGSize(width: arena.width / scale, height: arena.height / scale) }

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        guard arena.width > 0, arena.height > 0 else { return }
        if let console = layout.console { drawConsole(ctx, console) }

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
        drawLabels(a)

        drawRoster(ctx)
        drawMessages(ctx)
        for pad in layout.pads { drawPad(ctx, pad) }
        drawCountdownAndEnd(ctx)
    }

    // MARK: Fondo

    private func drawSpace(_ ctx: GraphicsContext) {
        ctx.fill(Path(arena), with: .linearGradient(
            Gradient(colors: [Color(hex: 0x05061A), Color(hex: 0x0D0A2E), Color(hex: 0x050414)]),
            startPoint: CGPoint(x: arena.minX, y: arena.minY), endPoint: CGPoint(x: arena.maxX, y: arena.maxY)))
        // Nebulosas.
        let blobs: [(CGFloat, CGFloat, CGFloat, UInt32)] = [(0.2, 0.25, 0.55, 0x7A2B8F), (0.85, 0.7, 0.6, 0x1A4FBF), (0.55, 0.95, 0.45, 0xB0306A)]
        for (fx, fy, fr, hex) in blobs {
            let c = CGPoint(x: arena.minX + arena.width * fx, y: arena.minY + arena.height * fy)
            let r = max(arena.width, arena.height) * fr
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [Color(hex: hex).opacity(0.32), .clear]), center: c, startRadius: 0, endRadius: r))
        }
        var stars = ctx
        stars.translateBy(x: arena.minX, y: arena.minY)
        SoloArcadeDraw.starfield(stars, size: arena.size, count: 70, seed: 21, time: engine.time, speed: 6)
        SoloArcadeDraw.starfield(stars, size: arena.size, count: 40, seed: 88, time: engine.time * 0.5, speed: 14)

        // Planeta con anillo.
        let pr = min(arena.width, arena.height) * 0.13
        let pc = CGPoint(x: arena.maxX - pr * 1.2, y: arena.minY + arena.height * 0.3)
        var ring = Path()
        ring.addEllipse(in: CGRect(x: pc.x - pr * 1.9, y: pc.y - pr * 0.45, width: pr * 3.8, height: pr * 0.9))
        var tilt = ctx
        tilt.translateBy(x: pc.x, y: pc.y)
        tilt.rotate(by: .degrees(-18))
        tilt.translateBy(x: -pc.x, y: -pc.y)
        tilt.stroke(ring, with: .color(Color(hex: 0xFFC9A0).opacity(0.25)), lineWidth: pr * 0.12)
        tilt.fill(Path(ellipseIn: CGRect(x: pc.x - pr, y: pc.y - pr, width: pr * 2, height: pr * 2)),
                  with: .radialGradient(Gradient(colors: [Color(hex: 0xFF9F6B), Color(hex: 0x8A2F5A), Color(hex: 0x1A0B2E)]),
                                        center: CGPoint(x: pc.x - pr * 0.4, y: pc.y - pr * 0.4), startRadius: 0, endRadius: pr * 1.5))
        var front = tilt
        front.clip(to: Path(CGRect(x: pc.x - pr * 2, y: pc.y, width: pr * 4, height: pr)))
        front.stroke(ring, with: .color(Color(hex: 0xFFC9A0).opacity(0.45)), lineWidth: pr * 0.12)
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

        // Llama del motor.
        if s.thrust > 0.1 {
            let flick = CGFloat(0.75 + 0.25 * sin(engine.time * 60 + Double(i)))
            let len = (14 + 16 * s.thrust) * flick
            var flame = Path()
            flame.move(to: CGPoint(x: -10, y: -5))
            flame.addQuadCurve(to: CGPoint(x: -10 - len, y: 0), control: CGPoint(x: -10 - len * 0.5, y: -6))
            flame.addQuadCurve(to: CGPoint(x: -10, y: 5), control: CGPoint(x: -10 - len * 0.5, y: 6))
            flame.closeSubpath()
            c.drawLayer { l in
                l.addFilter(.shadow(color: s.color, radius: 8))
                l.fill(flame, with: .linearGradient(Gradient(colors: [.white, s.color, s.color.opacity(0)]),
                                                     startPoint: CGPoint(x: -10, y: 0), endPoint: CGPoint(x: -10 - len, y: 0)))
            }
        }

        // Fuselaje.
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

        var shadow = c
        shadow.translateBy(x: 3, y: 4)
        shadow.fill(hull, with: .color(.black.opacity(0.4)))

        c.drawLayer { l in
            l.addFilter(.shadow(color: s.color.opacity(0.7), radius: 6))
            l.fill(hull, with: .linearGradient(Gradient(colors: [s.color, s.color.opacity(0.55), Color(hex: 0x1A1D2B)]),
                                               startPoint: CGPoint(x: 0, y: -17), endPoint: CGPoint(x: 0, y: 17)))
        }
        c.stroke(hull, with: .color(.white.opacity(0.55)), lineWidth: 1.2)
        // Franja central y cabina.
        var spine = Path()
        spine.move(to: CGPoint(x: 20, y: 0)); spine.addLine(to: CGPoint(x: -10, y: 0))
        c.stroke(spine, with: .color(.white.opacity(0.35)), lineWidth: 2)
        c.fill(Path(ellipseIn: CGRect(x: 2, y: -3.5, width: 11, height: 7)),
               with: .linearGradient(Gradient(colors: [Color(hex: 0xBFF3FF), Color(hex: 0x1B6FA8)]), startPoint: CGPoint(x: 2, y: -3), endPoint: CGPoint(x: 12, y: 3)))
        // Luces de las alas.
        c.fill(Path(ellipseIn: CGRect(x: -12, y: -16, width: 3, height: 3)), with: .color(Color(hex: 0xFF4D5E)))
        c.fill(Path(ellipseIn: CGRect(x: -12, y: 13, width: 3, height: 3)), with: .color(Color(hex: 0x3DDC84)))

        if s.hitFlash > 0 {
            c.fill(hull, with: .color(.white.opacity(min(1, s.hitFlash / 0.14))))
        }
        if s.shield > 0 {
            let pulse = 0.5 + 0.5 * sin(engine.time * 10)
            ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 26, y: p.y - 26, width: 52, height: 52)), with: .color(s.color.opacity(0.35 + 0.35 * pulse)), lineWidth: 2)
        }

        // Vida.
        let pipW: CGFloat = 7, gap: CGFloat = 2.5
        let total = CGFloat(EscuadronEngine.maxHP) * pipW + CGFloat(EscuadronEngine.maxHP - 1) * gap
        for k in 0..<EscuadronEngine.maxHP {
            let r = CGRect(x: p.x - total / 2 + CGFloat(k) * (pipW + gap), y: p.y + 26, width: pipW, height: 3.5)
            ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(k < s.hp ? s.color : .white.opacity(0.15)))
        }
    }

    private func drawLabels(_ ctx: GraphicsContext) {
        for s in engine.ships where s.alive {
            let p = CGPoint(x: arena.minX + s.pos.x * scale, y: arena.minY + s.pos.y * scale - 32 * scale - 6)
            ctx.draw(Text(s.name).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundColor(s.color.opacity(0.9)), at: p)
        }
    }

    private func drawBullets(_ ctx: GraphicsContext) {
        for b in engine.bullets {
            let color = engine.ships[b.owner].color
            let speed = max(1, hypot(b.vel.dx, b.vel.dy))
            let tail = CGPoint(x: b.pos.x - b.vel.dx / speed * 16, y: b.pos.y - b.vel.dy / speed * 16)
            var path = Path()
            path.move(to: tail); path.addLine(to: b.pos)
            ctx.stroke(path, with: .color(color.opacity(0.45)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            ctx.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        }
    }

    private func drawParticles(_ ctx: GraphicsContext, rings: Bool) {
        for p in engine.particles where p.ring == rings {
            let t = 1 - p.life / p.maxLife
            if p.ring {
                let r = p.size * CGFloat(0.2 + t)
                ctx.stroke(Path(ellipseIn: CGRect(x: p.pos.x - r, y: p.pos.y - r, width: r * 2, height: r * 2)),
                           with: .color(p.color.opacity(0.8 * (1 - t))), lineWidth: 6 * CGFloat(1 - t) + 1)
                ctx.fill(Path(ellipseIn: CGRect(x: p.pos.x - r * 0.6, y: p.pos.y - r * 0.6, width: r * 1.2, height: r * 1.2)),
                         with: .radialGradient(Gradient(colors: [.white.opacity(0.9 * (1 - t)), Color(hex: 0xFFC733).opacity(0.5 * (1 - t)), .clear]),
                                               center: p.pos, startRadius: 0, endRadius: r * 0.6))
            } else {
                let r = p.size * CGFloat(1 - t * 0.6)
                ctx.fill(Path(ellipseIn: CGRect(x: p.pos.x - r, y: p.pos.y - r, width: r * 2, height: r * 2)), with: .color(p.color.opacity(1 - t)))
            }
        }
    }

    // MARK: Interfaz

    private var portrait: Bool { arena.height >= arena.width }

    /// Las 5 naves con su vida, en una tira al centro de un borde libre.
    private func drawRoster(_ ctx: GraphicsContext) {
        let itemW: CGFloat = 46
        let total = itemW * CGFloat(engine.ships.count)
        let twoHumans = layout.pads.count == 2
        let y: CGFloat
        if twoHumans && portrait {
            y = arena.midY - 40
        } else if twoHumans {
            y = arena.maxY - 22
        } else {
            y = arena.minY + 22
        }
        let rect = CGRect(x: arena.midX - total / 2 - 6, y: y - 15, width: total + 12, height: 30)
        ctx.fill(Path(roundedRect: rect, cornerRadius: 15), with: .color(.black.opacity(0.35)))
        for (k, s) in engine.ships.enumerated() {
            let cx = rect.minX + 6 + itemW * (CGFloat(k) + 0.5)
            var icon = Path()
            icon.move(to: CGPoint(x: cx - 12, y: y - 6)); icon.addLine(to: CGPoint(x: cx - 2, y: y)); icon.addLine(to: CGPoint(x: cx - 12, y: y + 6)); icon.closeSubpath()
            ctx.fill(icon, with: .color(s.alive ? s.color : .white.opacity(0.2)))
            let label = s.alive ? Text("\(s.hp)").foregroundColor(.white) : Text("✕").foregroundColor(Color(hex: 0xFF4D5E))
            ctx.draw(label.font(.system(size: 12, weight: .black, design: .rounded)), at: CGPoint(x: cx + 8, y: y))
        }
    }

    private func drawMessages(_ ctx: GraphicsContext) {
        var y = arena.midY + (layout.pads.count == 2 && portrait ? -8 : -arena.height * 0.28)
        for m in engine.messages.suffix(3) {
            let age = engine.time - m.time
            var c = ctx
            c.opacity = age > 2 ? max(0, (2.6 - age) / 0.6) : 1
            c.draw(Text(m.text).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(m.color), at: CGPoint(x: arena.midX, y: y))
            y += 18
        }
    }

    private func drawPad(_ ctx: GraphicsContext, _ pad: EscuadronPad) {
        let ship = engine.ships.first { $0.controller == .human(seat: pad.seat) }
        let color = ship?.color ?? .white
        let dead = !(ship?.alive ?? true)
        var c = ctx
        if dead { c.opacity = 0.3 }

        // Palanca.
        let r = pad.stickRadius
        c.fill(Path(ellipseIn: CGRect(x: pad.stick.x - r, y: pad.stick.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.07)))
        c.stroke(Path(ellipseIn: CGRect(x: pad.stick.x - r, y: pad.stick.y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(0.5)), lineWidth: 2)
        let v = input.knobs[pad.seat] ?? .zero
        let kr = r * 0.45
        let k = CGPoint(x: pad.stick.x + v.dx * r * 0.6, y: pad.stick.y + v.dy * r * 0.6)
        c.fill(Path(ellipseIn: CGRect(x: k.x - kr, y: k.y - kr, width: kr * 2, height: kr * 2)),
               with: .radialGradient(Gradient(colors: [.white.opacity(0.85), color.opacity(0.7)]), center: CGPoint(x: k.x - kr * 0.3, y: k.y - kr * 0.3), startRadius: 0, endRadius: kr * 1.3))

        // Disparo.
        let fr = pad.fireRadius
        let on = input.firing.contains(pad.seat)
        let fireRect = CGRect(x: pad.fire.x - fr, y: pad.fire.y - fr, width: fr * 2, height: fr * 2)
        c.fill(Path(ellipseIn: fireRect), with: .radialGradient(
            Gradient(colors: [Color(hex: 0xFF6B6B).opacity(on ? 0.95 : 0.55), Color(hex: 0xB0203A).opacity(on ? 0.8 : 0.35)]),
            center: CGPoint(x: pad.fire.x - fr * 0.3, y: pad.fire.y - fr * 0.3), startRadius: 0, endRadius: fr * 1.3))
        c.stroke(Path(ellipseIn: fireRect), with: .color(.white.opacity(on ? 0.8 : 0.35)), lineWidth: 2)

        var label = c
        label.translateBy(x: pad.fire.x, y: pad.fire.y)
        label.rotate(by: .radians(pad.rotation))
        label.draw(Text(Image(systemName: "scope")).font(.system(size: fr * 0.7, weight: .bold)).foregroundColor(.white), at: .zero)
        if let ship {
            var name = c
            name.translateBy(x: pad.stick.x, y: pad.stick.y)
            name.rotate(by: .radians(pad.rotation))
            name.draw(Text(dead ? "\(ship.name) · derribado" : ship.name).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(color),
                      at: CGPoint(x: 0, y: -r - 12))
        }
    }

    private func drawConsole(_ ctx: GraphicsContext, _ rect: CGRect) {
        let p = Path(roundedRect: rect.insetBy(dx: 8, dy: 8), cornerRadius: 26)
        ctx.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: 0x1B1F33), Color(hex: 0x0B0D18)]),
                                          startPoint: CGPoint(x: rect.midX, y: rect.minY), endPoint: CGPoint(x: rect.midX, y: rect.maxY)))
        ctx.stroke(p, with: .color(.white.opacity(0.1)), lineWidth: 1)
        ctx.draw(Text("ESCUADRÓN 5").font(.system(size: 12, weight: .black, design: .rounded)).foregroundColor(.white.opacity(0.3)),
                 at: CGPoint(x: rect.midX, y: rect.midY))
    }

    private func drawCountdownAndEnd(_ ctx: GraphicsContext) {
        let center = CGPoint(x: arena.midX, y: arena.midY)
        let rotations: [Double] = layout.pads.count == 2 ? layout.pads.map(\.rotation) : [0]
        func banner(_ title: String, _ color: Color, _ subtitle: String? = nil) {
            for (k, rot) in rotations.enumerated() {
                var c = ctx
                let offset: CGFloat = rotations.count == 2 ? (portrait ? (k == 0 ? 70 : -70) : 0) : 0
                let offsetX: CGFloat = rotations.count == 2 && !portrait ? (k == 0 ? -90 : 90) : 0
                c.translateBy(x: center.x + offsetX, y: center.y + offset)
                c.rotate(by: .radians(rot))
                SoloArcadeDraw.banner(c, at: .zero, title: title, subtitle: subtitle, size: 34, color: color)
            }
        }
        if engine.isCountingDown {
            let left = EscuadronEngine.countdown - engine.time
            let n = Int(ceil(left / (EscuadronEngine.countdown / 3)))
            banner(n > 0 ? "\(n)" : "¡Fuego!", Theme.accent, "Derriba a las otras 4 naves")
        } else if engine.time - EscuadronEngine.countdown < 0.6 {
            banner("¡Fuego!", Theme.accent)
        }
        if let w = engine.winnerShip {
            let s = engine.ships[w]
            banner(s.alive ? "¡\(s.name) gana!" : "¡Gana \(s.name)!", s.color)
        }
    }
}
