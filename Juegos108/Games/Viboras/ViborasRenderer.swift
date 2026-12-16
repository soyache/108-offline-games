import SwiftUI

/// Dibuja la arena con aspecto pseudo-3D: piso de baldosas hexagonales en relieve, comida que
/// brilla y víboras como tubos brillantes con sombra, franjas y ojos.
@MainActor
struct ViborasRenderer {
    let engine: ViborasEngine
    let layout: ViborasLayout
    let input: ViborasInput
    let now: Double

    private var world: CGRect { layout.world }
    private var hud: CGRect { layout.hud }
    private var scale: CGFloat {
        engine.cameraZoom * min(world.width, world.height) / 640
    }

    func toScreen(_ p: CGPoint) -> CGPoint {
        CGPoint(x: world.midX + (p.x - engine.camera.x) * scale, y: world.midY + (p.y - engine.camera.y) * scale)
    }

    /// Rectángulo visible en coordenadas del mundo.
    private var visible: CGRect {
        let w = world.width / scale, h = world.height / scale
        return CGRect(x: engine.camera.x - w / 2, y: engine.camera.y - h / 2, width: w, height: h)
    }

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        guard world.width > 0, world.height > 0 else { return }
        if let pad = layout.controls { drawControlPad(ctx, pad) }

        var arena = ctx
        arena.clip(to: Path(world))
        arena.fill(Path(world), with: .color(Color(hex: 0x070A12)))

        var w = arena
        w.translateBy(x: world.midX, y: world.midY)
        w.scaleBy(x: scale, y: scale)
        w.translateBy(x: -engine.camera.x, y: -engine.camera.y)

        drawFloor(w)
        drawBorder(w)
        drawFood(w)
        drawSnakes(w)
        drawNames(arena)

        // Viñeta para dar profundidad.
        arena.fill(Path(world), with: .radialGradient(
            Gradient(colors: [.clear, .clear, .black.opacity(0.55)]),
            center: CGPoint(x: world.midX, y: world.midY),
            startRadius: 0, endRadius: max(world.width, world.height) * 0.75))

        drawHUD(ctx)
    }

    // MARK: Piso

    private func drawFloor(_ ctx: GraphicsContext) {
        let R: CGFloat = 44
        let hexW = sqrt(3) * R
        let rowH = 1.5 * R
        let v = visible.insetBy(dx: -R * 2, dy: -R * 2)
        let rowStart = Int(floor(v.minY / rowH)), rowEnd = Int(ceil(v.maxY / rowH))
        let colStart = Int(floor(v.minX / hexW)) - 1, colEnd = Int(ceil(v.maxX / hexW)) + 1
        guard (rowEnd - rowStart) * (colEnd - colStart) < 6000 else { return }

        var tiles = Path()
        var lit = Path()
        var dark = Path()
        let limit = ViborasEngine.arenaRadius + R
        let inset: CGFloat = 0.86
        for row in rowStart...rowEnd {
            let y = CGFloat(row) * rowH
            let shift = row.isMultiple(of: 2) ? 0 : hexW / 2
            for col in colStart...colEnd {
                let x = CGFloat(col) * hexW + shift
                guard hypot(x, y) < limit else { continue }
                var corners: [CGPoint] = []
                for k in 0..<6 {
                    let a = CGFloat.pi / 3 * CGFloat(k) - .pi / 2
                    corners.append(CGPoint(x: x + cos(a) * R * inset, y: y + sin(a) * R * inset))
                }
                tiles.addLines(corners)
                tiles.closeSubpath()
                // Arista superior izquierda iluminada, inferior derecha en sombra (relieve).
                lit.move(to: corners[3]); lit.addLine(to: corners[4]); lit.addLine(to: corners[5]); lit.addLine(to: corners[0])
                dark.move(to: corners[0]); dark.addLine(to: corners[1]); dark.addLine(to: corners[2]); dark.addLine(to: corners[3])
            }
        }
        ctx.fill(tiles, with: .color(Color(hex: 0x151C2C)))
        ctx.stroke(lit, with: .color(Color(hex: 0x2C3954)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        ctx.stroke(dark, with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
    }

    private func drawBorder(_ ctx: GraphicsContext) {
        let R = ViborasEngine.arenaRadius
        let circle = Path(ellipseIn: CGRect(x: -R, y: -R, width: R * 2, height: R * 2))
        var outside = Path(visible.insetBy(dx: -200, dy: -200))
        outside.addPath(circle)
        ctx.fill(outside, with: .color(Color(hex: 0x3A0716).opacity(0.85)), style: FillStyle(eoFill: true))
        let pulse = 0.6 + 0.4 * sin(now * 3)
        ctx.stroke(circle, with: .color(Color(hex: 0xFF2F55).opacity(0.25 * pulse)), lineWidth: 40)
        ctx.stroke(circle, with: .color(Color(hex: 0xFF2F55).opacity(0.5)), lineWidth: 14)
        ctx.stroke(circle, with: .color(Color(hex: 0xFF9AAE)), lineWidth: 4)
    }

    // MARK: Comida

    private func drawFood(_ ctx: GraphicsContext) {
        let v = visible.insetBy(dx: -20, dy: -20)
        let colors = ViborasSkin.foodColors
        for f in engine.food where v.contains(f.pos) {
            let pulse = 1 + 0.18 * CGFloat(sin(now * 3.2 + f.phase))
            let r = f.radius * pulse
            let c = colors[f.color % colors.count]
            let fade = f.isDrop && f.life < 3 ? max(0, f.life / 3) : 1
            ctx.fill(Path(ellipseIn: CGRect(x: f.pos.x - r * 2.4, y: f.pos.y - r * 2.4, width: r * 4.8, height: r * 4.8)), with: .color(c.opacity(0.16 * fade)))
            ctx.fill(Path(ellipseIn: CGRect(x: f.pos.x - r, y: f.pos.y - r, width: r * 2, height: r * 2)), with: .color(c.opacity(fade)))
            let hr = r * 0.42
            ctx.fill(Path(ellipseIn: CGRect(x: f.pos.x - r * 0.45 - hr / 2, y: f.pos.y - r * 0.5 - hr / 2, width: hr, height: hr)), with: .color(.white.opacity(0.75 * fade)))
        }
    }

    // MARK: Víboras

    private func drawSnakes(_ ctx: GraphicsContext) {
        let v = visible.insetBy(dx: -40, dy: -40)
        let ordered = engine.snakes.filter { $0.alive && !$0.isPlayer } + engine.snakes.filter { $0.alive && $0.isPlayer }
        for s in ordered where s.bounds.intersects(v) && s.samples.count > 1 {
            var c = ctx
            if s.isGhost { c.opacity = 0.45 + 0.35 * (0.5 + 0.5 * sin(now * 14)) }
            drawSnake(c, s)
        }
    }

    private func drawSnake(_ ctx: GraphicsContext, _ s: ViborasSnake) {
        let r = s.radius
        let pts = Array(s.samples.reversed())
        var body = Path()
        body.addLines(pts)
        let round = { (w: CGFloat) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }

        // Sombra en el piso.
        var shadow = ctx
        shadow.translateBy(x: r * 0.35, y: r * 0.55)
        shadow.stroke(body, with: .color(.black.opacity(0.45)), style: round(r * 2.1))

        if s.boosting {
            let glow = 0.35 + 0.2 * sin(now * 20)
            ctx.stroke(body, with: .color(s.skin.glow.opacity(glow)), style: round(r * 2 + 14))
        }

        // Contorno y cuerpo.
        ctx.stroke(body, with: .color(.black.opacity(0.6)), style: round(r * 2 + 3))
        ctx.stroke(body, with: .color(s.skin.body), style: round(r * 2))

        // Franjas.
        let stripeR = r * 0.9
        for (k, p) in s.samples.enumerated().reversed() where k > 1 && (k / 3) % 2 == 1 {
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - stripeR, y: p.y - stripeR, width: stripeR * 2, height: stripeR * 2)), with: .color(s.skin.stripe))
        }

        // Volumen: lado en sombra, brillo y reflejo.
        var shade = ctx
        shade.translateBy(x: r * 0.42, y: r * 0.5)
        shade.stroke(body, with: .color(.black.opacity(0.24)), style: round(r * 0.95))
        var lightCtx = ctx
        lightCtx.translateBy(x: -r * 0.28, y: -r * 0.34)
        lightCtx.stroke(body, with: .color(.white.opacity(0.22)), style: round(r * 0.9))
        var spec = ctx
        spec.translateBy(x: -r * 0.36, y: -r * 0.46)
        spec.stroke(body, with: .color(.white.opacity(0.45)), style: round(r * 0.26))

        drawHead(ctx, s)
    }

    private func drawHead(_ ctx: GraphicsContext, _ s: ViborasSnake) {
        let r = s.radius
        let h = s.head
        let hr = r * 1.12
        ctx.fill(Path(ellipseIn: CGRect(x: h.x - hr - 1.5, y: h.y - hr - 1.5, width: hr * 2 + 3, height: hr * 2 + 3)), with: .color(.black.opacity(0.6)))
        ctx.fill(Path(ellipseIn: CGRect(x: h.x - hr, y: h.y - hr, width: hr * 2, height: hr * 2)), with: .color(s.skin.body))
        ctx.fill(Path(ellipseIn: CGRect(x: h.x - hr * 0.75, y: h.y - hr * 0.85, width: hr * 1.1, height: hr * 0.9)), with: .color(.white.opacity(0.22)))

        let a = s.angle
        let fx = CGFloat(cos(a)), fy = CGFloat(sin(a))
        let look = s.targetAngle
        let lx = CGFloat(cos(look)), ly = CGFloat(sin(look))
        for side in [-1.0, 1.0] as [CGFloat] {
            let e = CGPoint(x: h.x + fx * r * 0.35 - fy * r * 0.5 * side, y: h.y + fy * r * 0.35 + fx * r * 0.5 * side)
            let er = r * 0.42
            ctx.fill(Path(ellipseIn: CGRect(x: e.x - er, y: e.y - er, width: er * 2, height: er * 2)), with: .color(.white))
            let pr = r * 0.24
            let p = CGPoint(x: e.x + lx * er * 0.38, y: e.y + ly * er * 0.38)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - pr, y: p.y - pr, width: pr * 2, height: pr * 2)), with: .color(Color(hex: 0x10131C)))
            let gr = pr * 0.4
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - pr * 0.4 - gr / 2, y: p.y - pr * 0.45 - gr / 2, width: gr, height: gr)), with: .color(.white))
        }
    }

    private func drawNames(_ ctx: GraphicsContext) {
        let v = visible
        for s in engine.snakes where s.alive && v.contains(s.head) {
            let p = toScreen(s.head)
            let y = p.y - s.radius * scale * 1.2 - 12
            ctx.draw(
                Text(s.isPlayer ? "Tú" : s.name)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(s.isPlayer ? Theme.accent : .white.opacity(0.75)),
                at: CGPoint(x: p.x, y: y)
            )
        }
    }

    // MARK: Interfaz

    private func drawHUD(_ ctx: GraphicsContext) {
        drawStatusPill(ctx)
        drawLeaderboard(ctx)
        drawScore(ctx)
        drawFeed(ctx)
        drawMinimap(ctx)
        if engine.phase == .playing {
            drawBoostButton(ctx)
            drawJoystick(ctx)
        }
        if engine.phase == .connecting { drawConnecting(ctx) }
        if engine.phase == .dead { drawDeath(ctx) }
    }

    private func panel(_ ctx: GraphicsContext, _ rect: CGRect, radius: CGFloat = 12) {
        let p = Path(roundedRect: rect, cornerRadius: radius)
        ctx.fill(p, with: .color(Color(hex: 0x0A0E18).opacity(0.62)))
        ctx.stroke(p, with: .color(.white.opacity(0.1)), lineWidth: 1)
    }

    private func drawStatusPill(_ ctx: GraphicsContext) {
        let pingColor: Color = engine.ping < 60 ? Color(hex: 0x3DDC84) : (engine.ping < 90 ? Color(hex: 0xFFD23F) : Color(hex: 0xFF4D5E))
        let online = engine.phase == .connecting
            ? Text("CONECTANDO…").foregroundColor(Color(hex: 0xFFD23F))
            : Text("● ").foregroundColor(Color(hex: 0x3DDC84)) + Text("EN LÍNEA").foregroundColor(.white.opacity(0.85))
        let text = online
            + Text("  \(engine.aliveCount) jugadores  ").foregroundColor(.white.opacity(0.6))
            + Text("\(engine.ping) ms").foregroundColor(pingColor)
        let resolved = ctx.resolve(text.font(.system(size: 10, weight: .heavy, design: .rounded)).monospacedDigit())
        let sz = resolved.measure(in: CGSize(width: 400, height: 40))
        // Centrado, pero sin chocar con el botón de salir ni con la tabla.
        let x = max(hud.minX + 56, min(hud.midX - sz.width / 2, hud.maxX - leaderboardWidth - 20 - sz.width - 16))
        let rect = CGRect(x: x, y: hud.minY + 10, width: sz.width + 16, height: sz.height + 8)
        if rect.maxX < hud.maxX - leaderboardWidth - 12 {
            panel(ctx, rect, radius: rect.height / 2)
            ctx.draw(resolved, at: CGPoint(x: rect.midX, y: rect.midY))
        }
    }

    private var leaderboardWidth: CGFloat { min(168, max(128, hud.width * 0.36)) }

    private func drawLeaderboard(_ ctx: GraphicsContext) {
        let rows = engine.leaderboard
        let rowH: CGFloat = hud.height < 420 ? 13 : 15
        let shown = hud.height < 360 ? Array(rows.prefix(5)) : rows
        let you = rows.contains(where: \.isPlayer) ? nil : engine.player.flatMap { p in p.alive ? p : nil }
        let width = leaderboardWidth
        let height = 26 + CGFloat(shown.count) * rowH + (you != nil ? rowH + 6 : 0) + 6
        let rect = CGRect(x: hud.maxX - width - 10, y: hud.minY + 10, width: width, height: height)
        panel(ctx, rect)
        ctx.draw(Text("CLASIFICACIÓN").font(.system(size: 10, weight: .black, design: .rounded)).foregroundColor(Theme.accent),
                 at: CGPoint(x: rect.minX + 10, y: rect.minY + 13), anchor: .leading)
        var y = rect.minY + 28 + rowH / 2
        for row in shown {
            drawRow(ctx, rank: row.rank, name: row.name, score: row.score, color: row.color, highlight: row.isPlayer, y: y, rect: rect)
            y += rowH
        }
        if let you {
            y += 6
            drawRow(ctx, rank: engine.playerRank, name: you.name, score: you.score, color: you.skin.body, highlight: true, y: y, rect: rect)
        }
    }

    private func drawRow(_ ctx: GraphicsContext, rank: Int, name: String, score: Int, color: Color, highlight: Bool, y: CGFloat, rect: CGRect) {
        let font = Font.system(size: 10.5, weight: highlight ? .heavy : .semibold, design: .rounded).monospacedDigit()
        if highlight {
            ctx.fill(Path(roundedRect: CGRect(x: rect.minX + 4, y: y - 7.5, width: rect.width - 8, height: 15), cornerRadius: 5), with: .color(Theme.accent.opacity(0.18)))
        }
        ctx.draw(Text("\(rank)").font(font).foregroundColor(.white.opacity(0.5)), at: CGPoint(x: rect.minX + 20, y: y), anchor: .trailing)
        ctx.fill(Path(ellipseIn: CGRect(x: rect.minX + 25, y: y - 3, width: 6, height: 6)), with: .color(color))
        let label = Text(highlight ? "\(name) (tú)" : name).font(font).foregroundColor(highlight ? Theme.accent : .white.opacity(0.88))
        var clip = ctx
        clip.clip(to: Path(CGRect(x: rect.minX + 35, y: y - 8, width: rect.width - 80, height: 16)))
        clip.draw(label, at: CGPoint(x: rect.minX + 35, y: y), anchor: .leading)
        ctx.draw(Text("\(score)").font(font).foregroundColor(.white.opacity(0.8)), at: CGPoint(x: rect.maxX - 9, y: y), anchor: .trailing)
    }

    private func drawScore(_ ctx: GraphicsContext) {
        guard let p = engine.player else { return }
        let origin = CGPoint(x: hud.minX + 14, y: hud.minY + 56)
        ctx.draw(Text("LONGITUD").font(.system(size: 10, weight: .black, design: .rounded)).foregroundColor(.white.opacity(0.55)),
                 at: origin, anchor: .topLeading)
        ctx.draw(Text("\(p.alive ? p.score : engine.finalScore)").font(Theme.titleFont(28)).foregroundColor(.white).monospacedDigit(),
                 at: CGPoint(x: origin.x, y: origin.y + 11), anchor: .topLeading)
        let rank = Text("Puesto ").foregroundColor(.white.opacity(0.55))
            + Text("#\(engine.playerRank)").foregroundColor(Theme.accent)
            + Text(" de \(engine.aliveCount)  ·  \(p.kills) elim.").foregroundColor(.white.opacity(0.55))
        ctx.draw(rank.font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit(),
                 at: CGPoint(x: origin.x, y: origin.y + 46), anchor: .topLeading)
    }

    private func drawFeed(_ ctx: GraphicsContext) {
        var y = hud.minY + (engine.player == nil ? 56 : 124)
        let maxWidth = max(120, hud.width - leaderboardWidth - 40)
        for item in engine.feed {
            let age = engine.time - item.time
            let alpha = age > 5.5 ? max(0, (7 - age) / 1.5) : 1
            let color: Color = item.kind == 1 ? Theme.accent : (item.kind == 2 ? Color(hex: 0x38D6FF) : .white.opacity(0.85))
            let icon = item.kind == 2 ? "person.fill.badge.plus" : "bolt.horizontal.fill"
            let text = (Text(Image(systemName: icon)) + Text("  " + item.text))
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(color)
            let resolved = ctx.resolve(text)
            let sz = resolved.measure(in: CGSize(width: maxWidth, height: 30))
            var c = ctx
            c.opacity = alpha
            panel(c, CGRect(x: hud.minX + 10, y: y, width: sz.width + 14, height: sz.height + 6), radius: 7)
            c.draw(resolved, at: CGPoint(x: hud.minX + 17, y: y + 3), anchor: .topLeading)
            y += sz.height + 10
        }
    }

    private func drawMinimap(_ ctx: GraphicsContext) {
        let c = layout.minimapCenter
        let r = layout.minimapRadius
        let disk = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.fill(disk, with: .color(Color(hex: 0x0A0E18).opacity(0.7)))
        ctx.stroke(disk, with: .color(Color(hex: 0xFF2F55).opacity(0.7)), lineWidth: 1.5)
        let k = r / ViborasEngine.arenaRadius
        for s in engine.snakes where s.alive && !s.isPlayer && s.mass > 60 {
            let d = min(4, 1.2 + CGFloat(s.mass) / 180)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x + s.head.x * k - d, y: c.y + s.head.y * k - d, width: d * 2, height: d * 2)), with: .color(s.skin.body.opacity(0.8)))
        }
        if let p = engine.player, p.alive {
            let pos = CGPoint(x: c.x + p.head.x * k, y: c.y + p.head.y * k)
            let blink = 0.6 + 0.4 * sin(now * 6)
            ctx.fill(Path(ellipseIn: CGRect(x: pos.x - 4, y: pos.y - 4, width: 8, height: 8)), with: .color(.white.opacity(blink)))
            let vw = world.width / scale * k, vh = world.height / scale * k
            ctx.stroke(Path(CGRect(x: pos.x - vw / 2, y: pos.y - vh / 2, width: vw, height: vh)), with: .color(.white.opacity(0.25)), lineWidth: 1)
        }
    }

    private func drawBoostButton(_ ctx: GraphicsContext) {
        let c = layout.boostCenter
        let r = layout.boostRadius
        let on = input.boost
        let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.fill(circle, with: .radialGradient(
            Gradient(colors: [Theme.accent.opacity(on ? 0.85 : 0.4), Color(hex: 0xFF8A3D).opacity(on ? 0.6 : 0.18)]),
            center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), startRadius: 0, endRadius: r * 1.3))
        ctx.stroke(circle, with: .color(.white.opacity(on ? 0.7 : 0.3)), lineWidth: 2)
        ctx.draw(Text(Image(systemName: "bolt.fill")).font(.system(size: r * 0.7, weight: .black)).foregroundColor(.white), at: c)
        ctx.draw(Text("TURBO").font(.system(size: 9, weight: .black, design: .rounded)).foregroundColor(.white.opacity(0.7)),
                 at: CGPoint(x: c.x, y: c.y + r + 9))
    }

    private func drawJoystick(_ ctx: GraphicsContext) {
        guard let o = input.origin, let cur = input.current else {
            if let pad = layout.controls {
                // Pista en el mando del modo laptop.
                let c = CGPoint(x: pad.minX + pad.width * 0.3, y: pad.midY)
                let r = min(pad.height * 0.32, 70)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.18)), lineWidth: 2)
                ctx.draw(Text("Desliza para girar").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.45)), at: c)
            }
            return
        }
        let r: CGFloat = 46
        ctx.fill(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.08)))
        ctx.stroke(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.3)), lineWidth: 2)
        var dx = cur.x - o.x, dy = cur.y - o.y
        let d = hypot(dx, dy)
        if d > r { dx *= r / d; dy *= r / d }
        let kr: CGFloat = 20
        ctx.fill(Path(ellipseIn: CGRect(x: o.x + dx - kr, y: o.y + dy - kr, width: kr * 2, height: kr * 2)), with: .color(.white.opacity(0.55)))
    }

    private func drawControlPad(_ ctx: GraphicsContext, _ pad: CGRect) {
        let p = Path(roundedRect: pad.insetBy(dx: 8, dy: 8), cornerRadius: 24)
        ctx.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: 0x1A2033), Color(hex: 0x0D111C)]),
                                          startPoint: CGPoint(x: pad.midX, y: pad.minY), endPoint: CGPoint(x: pad.midX, y: pad.maxY)))
        ctx.stroke(p, with: .color(.white.opacity(0.1)), lineWidth: 1)
    }

    private func drawConnecting(_ ctx: GraphicsContext) {
        ctx.fill(Path(world), with: .color(.black.opacity(0.55)))
        let c = CGPoint(x: hud.midX, y: hud.midY)
        let card = CGRect(x: c.x - 140, y: c.y - 78, width: 280, height: 156)
        panel(ctx, card, radius: 22)
        // Rueda de carga.
        let a = now * 5
        var arc = Path()
        arc.addArc(center: CGPoint(x: c.x, y: card.minY + 36), radius: 16, startAngle: .radians(a), endAngle: .radians(a + 4.4), clockwise: false)
        ctx.stroke(arc, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        let t = engine.time
        let found = min(engine.aliveCount + 1, 4 + Int(t * 9))
        let line1 = t < 0.9 ? "Buscando sala…" : (t < 1.8 ? "Conectando a \(engine.server)…" : "Entrando a la partida…")
        ctx.draw(Text(line1).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(.white),
                 at: CGPoint(x: c.x, y: card.minY + 80))
        ctx.draw(Text(verbatim: "Sala #\(engine.roomNumber)  ·  \(found)/\(engine.aliveCount + 1) jugadores").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.6)).monospacedDigit(),
                 at: CGPoint(x: c.x, y: card.minY + 106))
        ctx.draw(Text("ping \(engine.ping) ms").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Color(hex: 0x3DDC84)),
                 at: CGPoint(x: c.x, y: card.minY + 128))
    }

    private func drawDeath(_ ctx: GraphicsContext) {
        let age = engine.time - engine.deathTime
        var c = ctx
        c.opacity = min(1, age / 0.4)
        c.fill(Path(world), with: .color(Color(hex: 0x3A0716).opacity(0.35)))
        let center = CGPoint(x: hud.midX, y: hud.midY)
        c.draw(Text(engine.killerName.map { "Te eliminó \($0)" } ?? "¡Chocaste con el borde!")
                .font(Theme.titleFont(24)).foregroundColor(.white),
               at: CGPoint(x: center.x, y: center.y - 18))
        c.draw(Text("Longitud máxima \(engine.finalScore)  ·  Puesto #\(engine.finalRank)")
                .font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(Theme.accent).monospacedDigit(),
               at: CGPoint(x: center.x, y: center.y + 14))
    }
}
