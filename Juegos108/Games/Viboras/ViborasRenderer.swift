import SwiftUI

/// Dibuja la arena en estilo Arcade 80: fondo negro con rejilla azul, comida de colores puros y
/// víboras como tubos de colores planos con franjas, lado en sombra y brillo (dan volumen sin
/// degradados). El marcador va aparte (`drawHUD`) para que la letra quede nítida.
@MainActor
struct ViborasRenderer {
    let engine: ViborasEngine
    let layout: ViborasLayout
    let input: ViborasInput
    let now: Double

    private var world: CGRect { layout.world }
    private var hud: CGRect { layout.hud }
    private var scale: CGFloat {
        engine.cameraZoom * min(world.width, world.height) / 560
    }

    func toScreen(_ p: CGPoint) -> CGPoint {
        CGPoint(x: world.midX + (p.x - engine.camera.x) * scale, y: world.midY + (p.y - engine.camera.y) * scale)
    }

    /// Rectángulo visible en coordenadas del mundo.
    private var visible: CGRect {
        let w = world.width / scale, h = world.height / scale
        return CGRect(x: engine.camera.x - w / 2, y: engine.camera.y - h / 2, width: w, height: h)
    }

    // MARK: Mundo

    func drawWorld(_ ctx: GraphicsContext) {
        guard world.width > 0, world.height > 0 else { return }
        if let pad = layout.controls {
            ctx.fill(Path(pad), with: .color(.black))
        }
        var arena = ctx
        arena.clip(to: Path(world))
        arena.fill(Path(world), with: .color(.black))

        var w = arena
        w.translateBy(x: world.midX, y: world.midY)
        w.scaleBy(x: scale, y: scale)
        w.translateBy(x: -engine.camera.x, y: -engine.camera.y)

        drawFloor(w)
        drawBorder(w)
        drawFood(w)
        drawSnakes(w)
        engine.fx.dibuja(w)
    }

    private func drawFloor(_ ctx: GraphicsContext) {
        let R: CGFloat = 48
        let hexW = sqrt(3) * R
        let rowH = 1.5 * R
        let v = visible.insetBy(dx: -R * 2, dy: -R * 2)
        let rowStart = Int(floor(v.minY / rowH)), rowEnd = Int(ceil(v.maxY / rowH))
        let colStart = Int(floor(v.minX / hexW)) - 1, colEnd = Int(ceil(v.maxX / hexW)) + 1
        guard (rowEnd - rowStart) * (colEnd - colStart) < 6000 else { return }

        var edges = Path()
        var dots = Path()
        let limit = ViborasEngine.arenaRadius + R
        for row in rowStart...rowEnd {
            let y = CGFloat(row) * rowH
            let shift = row.isMultiple(of: 2) ? 0 : hexW / 2
            for col in colStart...colEnd {
                let x = CGFloat(col) * hexW + shift
                guard hypot(x, y) < limit else { continue }
                var corners: [CGPoint] = []
                for k in 0..<6 {
                    let a = CGFloat.pi / 3 * CGFloat(k) - .pi / 2
                    corners.append(CGPoint(x: x + cos(a) * R * 0.9, y: y + sin(a) * R * 0.9))
                }
                edges.addLines(corners)
                edges.closeSubpath()
                dots.addRect(CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
            }
        }
        ctx.stroke(edges, with: .color(Retro.darkBlue), lineWidth: 6)
        ctx.fill(dots, with: .color(Retro.darkBlue))
    }

    private func drawBorder(_ ctx: GraphicsContext) {
        let R = ViborasEngine.arenaRadius
        let circle = Path(ellipseIn: CGRect(x: -R, y: -R, width: R * 2, height: R * 2))
        var outside = Path(visible.insetBy(dx: -200, dy: -200))
        outside.addPath(circle)
        ctx.fill(outside, with: .color(Color(hex: 0x2A0008)), style: FillStyle(eoFill: true))
        // Franjas de peligro que parpadean.
        let blink = Int(now * 3) % 2 == 0
        ctx.stroke(circle, with: .color(blink ? Retro.red : Retro.darkRed), style: StrokeStyle(lineWidth: 16, dash: [40, 24]))
        ctx.stroke(circle, with: .color(Retro.red), lineWidth: 5)
    }

    private func drawFood(_ ctx: GraphicsContext) {
        let v = visible.insetBy(dx: -20, dy: -20)
        let colors = ViborasSkin.foodColors
        for f in engine.food where v.contains(f.pos) {
            // Late como un LED: dos tamaños, sin brillos difusos.
            let big = Int(now * 4 + f.phase) % 2 == 0
            let r = f.radius * (big ? 1.15 : 0.95)
            if f.isDrop && f.life < 3 && Int(now * 8) % 2 == 0 { continue }
            let c = colors[f.color % colors.count]
            ctx.fill(Path(ellipseIn: CGRect(x: f.pos.x - r, y: f.pos.y - r, width: r * 2, height: r * 2)), with: .color(c))
            let hr = max(2, r * 0.45)
            ctx.fill(Path(CGRect(x: f.pos.x - r * 0.55, y: f.pos.y - r * 0.6, width: hr, height: hr)), with: .color(.white))
        }
    }

    private func drawSnakes(_ ctx: GraphicsContext) {
        let v = visible.insetBy(dx: -40, dy: -40)
        let ordered = engine.snakes.filter { $0.alive && !$0.isPlayer } + engine.snakes.filter { $0.alive && $0.isPlayer }
        for s in ordered where s.bounds.intersects(v) && s.samples.count > 1 {
            // Recién llegadas: parpadean (no chocan ni matan todavía).
            if s.isGhost && Int(now * 10) % 2 == 0 { continue }
            drawSnake(ctx, s)
        }
    }

    private func drawSnake(_ ctx: GraphicsContext, _ s: ViborasSnake) {
        let r = s.radius
        var body = Path()
        body.addLines(Array(s.samples.reversed()))
        let round = { (w: CGFloat) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }

        // Sombra dura sobre el piso.
        var shadow = ctx
        shadow.translateBy(x: r * 0.45, y: r * 0.65)
        shadow.stroke(body, with: .color(Retro.darkBlue), style: round(r * 2))

        if s.boosting && Int(now * 16) % 2 == 0 {
            ctx.stroke(body, with: .color(.white), style: round(r * 2 + 8))
        }
        ctx.stroke(body, with: .color(.black), style: round(r * 2 + 4))
        ctx.stroke(body, with: .color(s.skin.body), style: round(r * 2))

        // Franjas.
        let stripeR = r * 0.92
        for (k, p) in s.samples.enumerated().reversed() where k > 1 && (k / 3) % 2 == 1 {
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - stripeR, y: p.y - stripeR, width: stripeR * 2, height: stripeR * 2)), with: .color(s.skin.stripe))
        }

        // Volumen con colores planos: lado en sombra y una tira de brillo.
        var shade = ctx
        shade.translateBy(x: r * 0.45, y: r * 0.55)
        shade.stroke(body, with: .color(.black.opacity(0.35)), style: round(r * 0.9))
        var light = ctx
        light.translateBy(x: -r * 0.38, y: -r * 0.46)
        light.stroke(body, with: .color(.white.opacity(0.75)), style: round(r * 0.32))

        drawHead(ctx, s)
    }

    private func drawHead(_ ctx: GraphicsContext, _ s: ViborasSnake) {
        let r = s.radius
        let h = s.head
        let hr = r * 1.12
        ctx.fill(Path(ellipseIn: CGRect(x: h.x - hr - 2, y: h.y - hr - 2, width: hr * 2 + 4, height: hr * 2 + 4)), with: .color(.black))
        ctx.fill(Path(ellipseIn: CGRect(x: h.x - hr, y: h.y - hr, width: hr * 2, height: hr * 2)), with: .color(s.skin.body))

        let a = s.angle
        let fx = CGFloat(cos(a)), fy = CGFloat(sin(a))
        let look = s.targetAngle
        let lx = CGFloat(cos(look)), ly = CGFloat(sin(look))
        for side in [-1.0, 1.0] as [CGFloat] {
            let e = CGPoint(x: h.x + fx * r * 0.35 - fy * r * 0.5 * side, y: h.y + fy * r * 0.35 + fx * r * 0.5 * side)
            let er = r * 0.44
            ctx.fill(Path(CGRect(x: e.x - er, y: e.y - er, width: er * 2, height: er * 2)), with: .color(.white))
            let pr = r * 0.26
            let p = CGPoint(x: e.x + lx * er * 0.4, y: e.y + ly * er * 0.4)
            ctx.fill(Path(CGRect(x: p.x - pr, y: p.y - pr, width: pr * 2, height: pr * 2)), with: .color(.black))
        }
    }

    // MARK: Marcador

    func drawHUD(_ ctx: GraphicsContext) {
        guard world.width > 0, world.height > 0 else { return }
        drawNames(ctx)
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

    private func text(_ s: String, _ size: CGFloat, _ color: Color) -> Text {
        Text(verbatim: s.uppercased()).font(Retro.font(size)).foregroundColor(color)
    }

    private func drawNames(_ ctx: GraphicsContext) {
        var c = ctx
        c.clip(to: Path(world))
        let v = visible
        for s in engine.snakes where s.alive && v.contains(s.head) {
            let p = toScreen(s.head)
            let y = p.y - s.radius * scale * 1.2 - 12
            c.draw(text(s.isPlayer ? "Tú" : s.name, 13, s.isPlayer ? Retro.yellow : .white), at: CGPoint(x: p.x, y: y))
        }
    }

    /// Teléfono cerrado en vertical: la clasificación se queda corta y los avisos van debajo.
    private var narrow: Bool { hud.width < 480 }
    private var leaderboardWidth: CGFloat { min(230, max(170, hud.width * 0.36)) }

    private func drawStatusPill(_ ctx: GraphicsContext) {
        let pingColor: Color = engine.ping < 60 ? Retro.green : (engine.ping < 90 ? Retro.yellow : Retro.red)
        let blink = Int(now * 2) % 2 == 0
        let online = engine.phase == .connecting
            ? text("Conectando", 13, Retro.yellow)
            : text("● ", 13, blink ? Retro.green : Retro.darkGreen) + text("En línea", 13, .white)
        let line = online + text("  \(engine.aliveCount) jug  ", 13, Retro.cyan) + text("\(engine.ping)ms", 13, pingColor)
        let resolved = ctx.resolve(line)
        let sz = resolved.measure(in: CGSize(width: 400, height: 40))
        let maxX = hud.maxX - leaderboardWidth - 20
        let x = max(hud.minX + 56, min(hud.midX - sz.width / 2, maxX - sz.width - 12))
        let rect = CGRect(x: x, y: hud.minY + 10, width: sz.width + 12, height: sz.height + 8)
        guard rect.maxX <= maxX else { return }
        Retro.panel(ctx, rect, border: Retro.blue)
        ctx.draw(resolved, at: CGPoint(x: rect.midX, y: rect.midY))
    }

    private func drawLeaderboard(_ ctx: GraphicsContext) {
        let rows = engine.leaderboard
        let rowH: CGFloat = 18
        // En pantallas bajas, solo los primeros: lo importante es ver la arena.
        let shown = Array(rows.prefix(hud.height < 620 || narrow ? 5 : 10))
        let you = shown.contains(where: \.isPlayer) ? nil : engine.player.flatMap { p in p.alive ? p : nil }
        let width = leaderboardWidth
        let height = 28 + CGFloat(shown.count) * rowH + (you != nil ? rowH + 6 : 0) + 6
        let rect = CGRect(x: hud.maxX - width - 10, y: hud.minY + 10, width: width, height: height)
        Retro.panel(ctx, rect, border: Retro.blue)
        ctx.draw(text("Clasificación", 13, Retro.yellow), at: CGPoint(x: rect.minX + 10, y: rect.minY + 14), anchor: .leading)
        var y = rect.minY + 30 + rowH / 2
        for row in shown {
            drawRow(ctx, rank: row.rank, name: row.name, score: row.score, color: row.color, highlight: row.isPlayer, y: y, rect: rect, rowH: rowH)
            y += rowH
        }
        if let you {
            y += 6
            drawRow(ctx, rank: engine.playerRank, name: you.name, score: you.score, color: you.skin.body, highlight: true, y: y, rect: rect, rowH: rowH)
        }
    }

    private func drawRow(_ ctx: GraphicsContext, rank: Int, name: String, score: Int, color: Color, highlight: Bool, y: CGFloat, rect: CGRect, rowH: CGFloat) {
        let ink: Color = highlight ? .black : .white
        if highlight {
            ctx.fill(Path(CGRect(x: rect.minX + 4, y: y - rowH / 2, width: rect.width - 8, height: rowH)), with: .color(Retro.yellow))
        }
        ctx.draw(text("\(rank)", 13, highlight ? .black : Retro.cyan), at: CGPoint(x: rect.minX + 26, y: y), anchor: .trailing)
        ctx.fill(Path(CGRect(x: rect.minX + 31, y: y - 4, width: 8, height: 8)), with: .color(highlight ? .black : color))
        var clip = ctx
        clip.clip(to: Path(CGRect(x: rect.minX + 44, y: y - 9, width: rect.width - 98, height: 18)))
        clip.draw(text(name, 13, ink), at: CGPoint(x: rect.minX + 44, y: y), anchor: .leading)
        ctx.draw(text("\(score)", 13, ink), at: CGPoint(x: rect.maxX - 9, y: y), anchor: .trailing)
    }

    private func drawScore(_ ctx: GraphicsContext) {
        guard let p = engine.player else { return }
        let origin = CGPoint(x: hud.minX + 14, y: hud.minY + 56)
        ctx.draw(text("Longitud", 13, Retro.cyan), at: origin, anchor: .topLeading)
        let value = p.alive ? p.score : engine.finalScore
        ctx.draw(text("\(value)", 30, Retro.red), at: CGPoint(x: origin.x + 2, y: origin.y + 18), anchor: .topLeading)
        ctx.draw(text("\(value)", 30, Retro.yellow), at: CGPoint(x: origin.x, y: origin.y + 16), anchor: .topLeading)
        let rank = text("Puesto ", 13, Retro.cyan) + text("#\(engine.playerRank)", 13, Retro.yellow) + text(" de \(engine.aliveCount)", 13, Retro.cyan)
        let kills = text("\(p.kills) elim", 13, Retro.cyan)
        if narrow {
            ctx.draw(rank, at: CGPoint(x: origin.x, y: origin.y + 54), anchor: .topLeading)
            ctx.draw(kills, at: CGPoint(x: origin.x, y: origin.y + 72), anchor: .topLeading)
        } else {
            ctx.draw(rank + text("  ", 13, Retro.cyan) + kills, at: CGPoint(x: origin.x, y: origin.y + 54), anchor: .topLeading)
        }
    }

    /// Avisos de la sala: pocos, en letra chica y un renglón cada uno, para no tapar la arena.
    private func drawFeed(_ ctx: GraphicsContext) {
        var y = hud.minY + (narrow ? 152 : engine.player == nil ? 56 : 130)
        let maxWidth = max(120, hud.width - (narrow ? 0 : leaderboardWidth) - 40)
        for item in engine.feed.suffix(narrow ? 2 : 3) {
            let age = engine.time - item.time
            if age > 4 { continue }
            if age > 3.4 && Int(now * 8) % 2 == 0 { continue }
            let color: Color = item.kind == 1 ? Retro.yellow : (item.kind == 2 ? Retro.cyan : .white)
            let icon = item.kind == 2 ? "+ " : "» "
            let resolved = ctx.resolve(text(icon + item.text, 10, color))
            let size = resolved.measure(in: CGSize(width: 1000, height: 20))
            let rect = CGRect(x: hud.minX + 10, y: y, width: min(size.width, maxWidth) + 8, height: size.height + 2)
            var row = ctx
            row.clip(to: Path(rect))
            row.fill(Path(rect), with: .color(.black.opacity(0.6)))
            row.draw(resolved, at: CGPoint(x: rect.minX + 4, y: rect.midY), anchor: .leading)
            y += rect.height + 2
        }
    }

    private func drawMinimap(_ ctx: GraphicsContext) {
        let c = layout.minimapCenter
        let r = layout.minimapRadius
        let disk = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.fill(disk, with: .color(.black))
        ctx.stroke(disk, with: .color(Retro.red), lineWidth: 3)
        let k = r / ViborasEngine.arenaRadius
        for s in engine.snakes where s.alive && !s.isPlayer && s.mass > 60 {
            let d = min(5, 2 + CGFloat(s.mass) / 200)
            ctx.fill(Retro.square(CGPoint(x: c.x + s.head.x * k, y: c.y + s.head.y * k), d), with: .color(s.skin.body))
        }
        if let p = engine.player, p.alive {
            let pos = CGPoint(x: c.x + p.head.x * k, y: c.y + p.head.y * k)
            if Int(now * 4) % 2 == 0 { ctx.fill(Retro.square(pos, 7), with: .color(.white)) }
            let vw = world.width / scale * k, vh = world.height / scale * k
            ctx.stroke(Path(CGRect(x: pos.x - vw / 2, y: pos.y - vh / 2, width: vw, height: vh)), with: .color(Retro.cyan), lineWidth: 1)
        }
    }

    private func drawBoostButton(_ ctx: GraphicsContext) {
        let c = layout.boostCenter
        let r = layout.boostRadius
        let on = input.boost
        let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        // Bloque con canto que se hunde, como el botón principal de la app.
        let edge = rect.offsetBy(dx: 4, dy: 4)
        ctx.fill(Path(edge), with: .color(Retro.red))
        let face = on ? edge : rect
        ctx.fill(Path(face), with: .color(on ? Retro.yellow : Retro.orange))
        ctx.draw(Text(Image(systemName: "bolt.fill")).font(.system(size: r * 0.62, weight: .black)).foregroundColor(.black),
                 at: CGPoint(x: face.midX, y: face.midY - r * 0.12))
        ctx.draw(text("Turbo", 13, .black), at: CGPoint(x: face.midX, y: face.maxY - 11))
    }

    private func drawJoystick(_ ctx: GraphicsContext) {
        guard let o = input.origin, let cur = input.current else {
            if let pad = layout.controls {
                let c = CGPoint(x: pad.minX + pad.width * 0.32, y: pad.midY)
                let r = min(pad.height * 0.32, 70)
                ctx.stroke(Path(CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Retro.blue), lineWidth: 3)
                ctx.draw(text("Desliza", 13, Retro.cyan), at: CGPoint(x: c.x, y: c.y - 10))
                ctx.draw(text("para girar", 13, Retro.cyan), at: CGPoint(x: c.x, y: c.y + 10))
            }
            return
        }
        let r: CGFloat = 46
        ctx.stroke(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2)), with: .color(Retro.cyan), lineWidth: 3)
        var dx = cur.x - o.x, dy = cur.y - o.y
        let d = hypot(dx, dy)
        if d > r { dx *= r / d; dy *= r / d }
        ctx.fill(Retro.square(CGPoint(x: o.x + dx, y: o.y + dy), 30), with: .color(Retro.cyan))
    }

    private func drawConnecting(_ ctx: GraphicsContext) {
        ctx.fill(Path(world), with: .color(.black.opacity(0.75)))
        let c = CGPoint(x: hud.midX, y: hud.midY)
        let card = CGRect(x: c.x - 150, y: c.y - 80, width: 300, height: 160)
        Retro.panel(ctx, card, border: Retro.blue, lineWidth: 3)
        // Barra de carga de bloques.
        let t = engine.time
        let blocks = 12
        let lit = Int(t * 6) % (blocks + 1)
        for k in 0..<blocks {
            let b = CGRect(x: card.minX + 30 + CGFloat(k) * 20, y: card.minY + 22, width: 16, height: 16)
            ctx.fill(Path(b), with: .color(k < lit ? Retro.yellow : Retro.darkGray))
        }
        let line1 = t < 0.9 ? "Buscando sala..." : (t < 1.8 ? "Conectando a \(engine.server)..." : "Entrando a la partida...")
        ctx.draw(text(line1, 13, .white), at: CGPoint(x: c.x, y: card.minY + 76))
        let found = min(engine.aliveCount + 1, 4 + Int(t * 9))
        ctx.draw(text("Sala #\(engine.roomNumber)  \(found)/\(engine.aliveCount + 1) jugadores", 13, Retro.cyan), at: CGPoint(x: c.x, y: card.minY + 104))
        ctx.draw(text("Ping \(engine.ping) ms", 13, Retro.green), at: CGPoint(x: c.x, y: card.minY + 128))
    }

    private func drawDeath(_ ctx: GraphicsContext) {
        let age = engine.time - engine.deathTime
        guard age > 0.25 else {
            ctx.fill(Path(world), with: .color(.white.opacity(0.5)))
            return
        }
        let center = CGPoint(x: hud.midX, y: hud.midY)
        let title = engine.killerName.map { "Te eliminó \($0)" } ?? "Chocaste con el borde"
        let resolved = ctx.resolve(text(title, 17, Retro.yellow))
        let sz = resolved.measure(in: CGSize(width: hud.width - 40, height: 60))
        let card = CGRect(x: center.x - max(sz.width, 220) / 2 - 16, y: center.y - 44, width: max(sz.width, 220) + 32, height: 88)
        Retro.panel(ctx, card, border: Retro.red, lineWidth: 3)
        ctx.draw(resolved, at: CGPoint(x: center.x, y: center.y - 14))
        ctx.draw(text("Máx \(engine.finalScore)  ·  Puesto #\(engine.finalRank)", 13, Retro.cyan), at: CGPoint(x: center.x, y: center.y + 16))
    }
}
