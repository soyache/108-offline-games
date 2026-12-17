import SwiftUI

/// Dibujo isométrico de Salto Pixel: piso de puntos, plataformas (cajas y cilindros) y el muñeco.
@MainActor
struct SaltoPixelRenderer {
    let engine: SaltoPixelEngine

    /// Puntos de pantalla por unidad del mundo.
    static let unit: CGFloat = 30
    /// Dónde queda el centro de la cámara dentro de la cancha (360 x 600).
    static let anchor = CGPoint(x: 180, y: 360)
    private static let cos30: CGFloat = 0.866
    private static let sin30: CGFloat = 0.5

    /// Punto del mundo (x, z, altura y) en la cancha.
    static func screen(_ e: SaltoPixelEngine, x: Double, z: Double, y: Double) -> CGPoint {
        let dx = CGFloat(x - e.cameraX), dz = CGFloat(z - e.cameraZ)
        return CGPoint(
            x: anchor.x + (dx - dz) * cos30 * unit,
            y: anchor.y - (dx + dz) * sin30 * unit - CGFloat(y) * unit
        )
    }

    private func p(_ x: Double, _ z: Double, _ y: Double) -> CGPoint {
        Self.screen(engine, x: x, z: z, y: y)
    }

    // MARK: Figuras

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
        drawFloor(ctx)

        let playerDepth = engine.playerX + engine.playerZ
        let sorted = engine.platforms.enumerated().sorted { ($0.element.x + $0.element.z) > ($1.element.x + $1.element.z) }
        var playerDrawn = false
        for (index, platform) in sorted {
            // Si cae por detrás de una plataforma, esa plataforma lo tapa.
            if engine.phase == .falling || engine.phase == .over, !playerDrawn, platform.x + platform.z < playerDepth - 0.01 {
                drawPlayer(ctx)
                playerDrawn = true
            }
            drawPlatform(ctx, platform, index: index)
        }
        if !playerDrawn { drawPlayer(ctx) }
        drawChargeBar(ctx)
    }

    private func drawFloor(_ ctx: GraphicsContext) {
        let cx = engine.cameraX.rounded(), cz = engine.cameraZ.rounded()
        for i in -11...11 {
            for j in -11...11 {
                let x = cx + Double(i), z = cz + Double(j)
                let q = p(x, z, 0)
                guard q.x > -4, q.x < 364, q.y > -4, q.y < 604 else { continue }
                let even = (Int(x) + Int(z)).isMultiple(of: 2)
                ctx.fill(Path(CGRect(x: q.x - 2, y: q.y - 2, width: 4, height: 4)), with: .color(even ? Arcade.darkGray : Arcade.darkBlue))
            }
        }
    }

    private func height(of index: Int) -> Double {
        let h = SaltoPixelEngine.platformHeight
        return index == engine.currentIndex ? h * (1 - 0.3 * engine.squash) : h
    }

    private func drawPlatform(_ ctx: GraphicsContext, _ pl: SaltoPixelEngine.Platform, index: Int) {
        let h = height(of: index)
        let a = pl.half
        switch pl.shape {
        case .box:
            let far = p(pl.x + a, pl.z + a, h), near = p(pl.x - a, pl.z - a, h)
            let right = p(pl.x + a, pl.z - a, h), left = p(pl.x - a, pl.z + a, h)
            let drop = CGFloat(h) * Self.unit
            func down(_ q: CGPoint) -> CGPoint { CGPoint(x: q.x, y: q.y + drop) }
            let leftFace = poly([left, near, down(near), down(left)])
            let rightFace = poly([near, right, down(right), down(near)])
            ctx.fill(leftFace, with: .color(pl.color))
            ctx.fill(leftFace, with: .color(.black.opacity(0.35)))
            ctx.fill(rightFace, with: .color(pl.color))
            ctx.fill(rightFace, with: .color(.black.opacity(0.6)))
            ctx.fill(poly([far, right, near, left]), with: .color(pl.color))
            // Arista frontal clara para que se lea la forma.
            ctx.fill(poly([near, CGPoint(x: near.x + 2, y: near.y), CGPoint(x: near.x + 2, y: near.y + drop), CGPoint(x: near.x - 2, y: near.y + drop), CGPoint(x: near.x - 2, y: near.y)]),
                     with: .color(.white.opacity(0.25)))
        case .cylinder:
            let top = p(pl.x, pl.z, h), bottom = p(pl.x, pl.z, 0)
            let w = CGFloat(a) * 2.449 * Self.unit, eh = CGFloat(a) * 1.414 * Self.unit
            let side = CGRect(x: top.x - w / 2, y: top.y, width: w, height: bottom.y - top.y)
            ctx.fill(Path(ellipseIn: CGRect(x: bottom.x - w / 2, y: bottom.y - eh / 2, width: w, height: eh)), with: .color(pl.color))
            ctx.fill(Path(side), with: .color(pl.color))
            ctx.fill(Path(ellipseIn: CGRect(x: bottom.x - w / 2, y: bottom.y - eh / 2, width: w, height: eh)), with: .color(.black.opacity(0.5)))
            ctx.fill(Path(side), with: .color(.black.opacity(0.5)))
            ctx.fill(Path(ellipseIn: CGRect(x: top.x - w / 2, y: top.y - eh / 2, width: w, height: eh)), with: .color(pl.color))
        }

        // Centro de la plataforma a la que hay que saltar.
        if index == engine.currentIndex + 1 {
            let c = p(pl.x, pl.z, h)
            if pl.bonus {
                ctx.fill(SoloArcadeDraw.star(center: CGPoint(x: c.x, y: c.y), outer: 11, inner: 5), with: .color(Arcade.magenta))
            } else {
                let blink = Int(engine.time * 3).isMultiple(of: 2)
                ctx.fill(Path(CGRect(x: c.x - 4, y: c.y - 3, width: 8, height: 6)), with: .color(blink ? .white : .black.opacity(0.5)))
            }
        } else if pl.bonus {
            let c = p(pl.x, pl.z, h)
            ctx.fill(SoloArcadeDraw.star(center: c, outer: 11, inner: 5), with: .color(Arcade.magenta))
        }
    }

    private func drawPlayer(_ ctx: GraphicsContext) {
        let onCurrent = engine.phase == .idle || engine.phase == .charging
        let y = onCurrent ? height(of: engine.currentIndex) : engine.playerY
        let feet = p(engine.playerX, engine.playerZ, y)
        let squash = CGFloat(engine.squash)
        let bodyH: CGFloat = 22 * (1 - 0.45 * squash)
        let bodyW: CGFloat = 14 + 4 * squash
        let color = engine.playerColor

        // Sombra plana en la plataforma durante el salto.
        if engine.phase == .jumping {
            let s = p(engine.playerX, engine.playerZ, SaltoPixelEngine.platformHeight)
            ctx.fill(Path(CGRect(x: s.x - 8, y: s.y - 2, width: 16, height: 4)), with: .color(.black.opacity(0.6)))
        }
        // Piernas, cuerpo y cabeza.
        ctx.fill(Path(CGRect(x: feet.x - bodyW / 2 + 1, y: feet.y - 6, width: 5, height: 6)), with: .color(.white))
        ctx.fill(Path(CGRect(x: feet.x + bodyW / 2 - 6, y: feet.y - 6, width: 5, height: 6)), with: .color(.white))
        let body = CGRect(x: feet.x - bodyW / 2, y: feet.y - 6 - bodyH, width: bodyW, height: bodyH)
        ctx.fill(Path(body), with: .color(color))
        let head = CGRect(x: feet.x - 7, y: body.minY - 14, width: 14, height: 13)
        ctx.fill(Path(head), with: .color(.white))
        ctx.fill(Path(CGRect(x: head.minX + 3, y: head.minY + 4, width: 3, height: 3)), with: .color(.black))
        ctx.fill(Path(CGRect(x: head.maxX - 6, y: head.minY + 4, width: 3, height: 3)), with: .color(.black))
        if engine.phase == .falling || engine.phase == .over {
            ctx.fill(Path(CGRect(x: head.minX + 4, y: head.maxY - 4, width: 6, height: 3)), with: .color(.black))
        }
    }

    private func drawChargeBar(_ ctx: GraphicsContext) {
        guard engine.phase == .charging else { return }
        let feet = p(engine.playerX, engine.playerZ, height(of: engine.currentIndex))
        let f = CGFloat(engine.charge / SaltoPixelEngine.maxJump)
        let frame = CGRect(x: feet.x + 16, y: feet.y - 52, width: 9, height: 46)
        ctx.fill(Path(frame), with: .color(Arcade.darkGray))
        let fill = CGRect(x: frame.minX + 2, y: frame.maxY - 2 - (frame.height - 4) * f, width: frame.width - 4, height: (frame.height - 4) * f)
        ctx.fill(Path(fill), with: .color(f > 0.85 ? Arcade.red : f > 0.5 ? Arcade.orange : Arcade.yellow))
    }

    private func poly(_ pts: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(pts)
        path.closeSubpath()
        return path
    }

    // MARK: Letreros

    func drawText(_ ctx: GraphicsContext, size: CGSize) {
        for popup in engine.popups where engine.time >= popup.born {
            let age = engine.time - popup.born
            let q = p(popup.x, popup.z, SaltoPixelEngine.platformHeight + 1.6 + age * 1.4)
            ctx.arcadeText(popup.text, size: 17, color: popup.color, at: q)
        }
        if engine.jumps == 0 && engine.phase == .idle {
            let blink = Int(engine.time * 2).isMultiple(of: 2)
            if blink {
                ctx.arcadeText("MANTÉN PRESIONADO", size: 17, color: Arcade.yellow, at: CGPoint(x: size.width / 2, y: 70))
                ctx.arcadeText("Y SUELTA PARA SALTAR", size: 13, color: .white, at: CGPoint(x: size.width / 2, y: 96))
            }
        }
        if engine.phase == .falling || engine.phase == .over {
            SoloArcadeDraw.banner(ctx, at: CGPoint(x: size.width / 2, y: 140), title: "¡TE CAÍSTE!", subtitle: "\(engine.score) PUNTOS", size: 27, color: Arcade.red)
        }
    }
}
