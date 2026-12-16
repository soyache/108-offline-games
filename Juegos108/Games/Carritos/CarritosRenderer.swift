import SwiftUI

/// Dibuja la carretera de noche con perspectiva: cielo de atardecer, sol de franjas, ciudad,
/// postes de luz, tráfico visto de atrás y tu carrito con sus faros.
@MainActor
struct CarritosRenderer {
    let engine: CarritosEngine

    private let horizon: CGFloat = 236
    private let bottom: CGFloat = 600
    private let laneWidth: CGFloat = 122
    private let depth: Double = 6

    /// Escala de perspectiva a la distancia `z`.
    private func s(_ z: Double) -> CGFloat { CGFloat(depth / (max(z, -depth * 0.9) + depth)) }

    private var curve: Double { sin(engine.distance * 0.0022) * 0.6 + sin(engine.distance * 0.0009) * 0.4 }

    /// Punto en pantalla del carril `x` a la distancia `z`.
    private func project(x: Double, z: Double, width: CGFloat) -> CGPoint {
        let k = s(z)
        let bend = CGFloat(curve) * pow(1 - k, 2) * 120
        return CGPoint(x: width / 2 + bend + CGFloat(x) * laneWidth * k, y: horizon + (bottom - horizon) * k)
    }

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        drawSky(ctx, size: size)
        drawRoad(ctx, size: size)
        drawObjects(ctx, size: size)
        drawEffects(ctx, size: size)
    }

    // MARK: Cielo

    private func drawSky(_ ctx: GraphicsContext, size: CGSize) {
        let sky = CGRect(x: 0, y: 0, width: size.width, height: horizon + 2)
        ctx.fill(Path(sky), with: .linearGradient(
            Gradient(colors: [Color(hex: 0x070418), Color(hex: 0x2A0B4A), Color(hex: 0x8A1F6B), Color(hex: 0xFF6A6A)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
        SoloArcadeDraw.starfield(ctx, size: CGSize(width: size.width, height: horizon * 0.55), count: 40, seed: 77, time: engine.time)

        // Sol retro de franjas.
        let sunX = size.width / 2 + CGFloat(curve) * -40
        let sunR: CGFloat = 78
        let sunCenter = CGPoint(x: sunX, y: horizon - 18)
        var sun = ctx
        sun.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: horizon)))
        sun.drawLayer { layer in
            layer.addFilter(.shadow(color: Color(hex: 0xFF5C8A).opacity(0.9), radius: 26))
            layer.fill(Path(ellipseIn: CGRect(x: sunCenter.x - sunR, y: sunCenter.y - sunR, width: sunR * 2, height: sunR * 2)),
                       with: .linearGradient(Gradient(colors: [Color(hex: 0xFFE66B), Color(hex: 0xFF5C8A)]),
                                             startPoint: CGPoint(x: 0, y: sunCenter.y - sunR), endPoint: CGPoint(x: 0, y: sunCenter.y + sunR * 0.4)))
        }
        for k in 0..<6 {
            let y = sunCenter.y - sunR * 0.05 + CGFloat(k) * 11
            sun.fill(Path(CGRect(x: sunCenter.x - sunR, y: y, width: sunR * 2, height: 2 + CGFloat(k) * 1.1)), with: .color(Color(hex: 0x5A1250)))
        }

        // Montañas y ciudad.
        var hills = Path()
        hills.move(to: CGPoint(x: 0, y: horizon))
        for k in 0...24 {
            let x = size.width * CGFloat(k) / 24
            let y = horizon - 26 - 22 * abs(sin(CGFloat(k) * 1.7 + 0.4)) - 10 * sin(CGFloat(k) * 0.6)
            hills.addLine(to: CGPoint(x: x, y: y))
        }
        hills.addLine(to: CGPoint(x: size.width, y: horizon))
        hills.closeSubpath()
        ctx.fill(hills, with: .color(Color(hex: 0x3B1250)))

        var rng = SoloArcadeRandom(seed: 9)
        var x: CGFloat = -10 + CGFloat(curve) * -18
        while x < size.width + 10 {
            let w = CGFloat.random(in: 12...26, using: &rng)
            let h = CGFloat.random(in: 16...58, using: &rng)
            let away = abs((x + w / 2) - size.width / 2)
            if away > 70 {
                let b = CGRect(x: x, y: horizon - h, width: w, height: h)
                ctx.fill(Path(b), with: .color(Color(hex: 0x1C0A2E)))
                for wy in stride(from: b.minY + 4, to: b.maxY - 3, by: 6) {
                    for wx in stride(from: b.minX + 3, to: b.maxX - 3, by: 5) where Int.random(in: 0..<3, using: &rng) == 0 {
                        ctx.fill(Path(CGRect(x: wx, y: wy, width: 2, height: 2)), with: .color(Color(hex: 0xFFD23F).opacity(0.75)))
                    }
                }
            }
            x += w + CGFloat.random(in: 1...6, using: &rng)
        }
    }

    // MARK: Carretera

    private func drawRoad(_ ctx: GraphicsContext, size: CGSize) {
        let stripe = 6.0
        let offset = engine.distance.truncatingRemainder(dividingBy: stripe)
        let half = Double(CarritosEngine.lanes) / 2
        var slices: [(z1: Double, z2: Double, odd: Bool)] = []
        var k = 0
        while true {
            let z1 = max(0, Double(k) * stripe - offset)
            let z2 = Double(k + 1) * stripe - offset
            if z2 > 0 {
                let index = Int(((engine.distance + z2 - stripe / 2) / stripe).rounded(.down))
                slices.append((z1, min(z2, CarritosEngine.spawnZ + 40), index % 2 == 0))
            }
            if z2 > CarritosEngine.spawnZ + 40 { break }
            k += 1
        }

        // De lejos hacia cerca.
        for slice in slices.reversed() {
            let nearC = project(x: 0, z: slice.z1, width: size.width)
            let farC = project(x: 0, z: slice.z2, width: size.width)
            let kn = s(slice.z1), kf = s(slice.z2)

            // Piso a los lados.
            let ground = Path(CGRect(x: 0, y: farC.y, width: size.width, height: nearC.y - farC.y + 1))
            ctx.fill(ground, with: .color(slice.odd ? Color(hex: 0x1B0B33) : Color(hex: 0x160828)))

            func quad(_ a: Double, _ b: Double, _ color: Color) {
                var p = Path()
                p.move(to: CGPoint(x: nearC.x + CGFloat(a) * laneWidth * kn, y: nearC.y + 1))
                p.addLine(to: CGPoint(x: nearC.x + CGFloat(b) * laneWidth * kn, y: nearC.y + 1))
                p.addLine(to: CGPoint(x: farC.x + CGFloat(b) * laneWidth * kf, y: farC.y))
                p.addLine(to: CGPoint(x: farC.x + CGFloat(a) * laneWidth * kf, y: farC.y))
                p.closeSubpath()
                ctx.fill(p, with: .color(color))
            }

            // Bordes de neón, orilla y asfalto.
            quad(-half - 0.55, half + 0.55, slice.odd ? Color(hex: 0x00E5FF).opacity(0.22) : Color(hex: 0xFF3B8D).opacity(0.22))
            quad(-half - 0.22, half + 0.22, slice.odd ? Color(hex: 0xFF3B5C) : Color(hex: 0xECEFF4))
            quad(-half, half, slice.odd ? Color(hex: 0x2B2D3B) : Color(hex: 0x272936))
        }

        // Rayas de los carriles: 3 unidades pintadas cada 8, sin importar las franjas de la orilla.
        let dash = 8.0
        let dashOffset = engine.distance.truncatingRemainder(dividingBy: dash)
        var dz = -dashOffset
        while dz < CarritosEngine.spawnZ {
            let z1 = max(0, dz), z2 = dz + 3
            if z2 > 0 {
                let n = project(x: 0, z: z1, width: size.width), f = project(x: 0, z: z2, width: size.width)
                let kn = s(z1), kf = s(z2)
                for lane in 1..<CarritosEngine.lanes {
                    let lx = CGFloat(Double(lane) - half)
                    var p = Path()
                    p.move(to: CGPoint(x: n.x + (lx - 0.025) * laneWidth * kn, y: n.y))
                    p.addLine(to: CGPoint(x: n.x + (lx + 0.025) * laneWidth * kn, y: n.y))
                    p.addLine(to: CGPoint(x: f.x + (lx + 0.025) * laneWidth * kf, y: f.y))
                    p.addLine(to: CGPoint(x: f.x + (lx - 0.025) * laneWidth * kf, y: f.y))
                    p.closeSubpath()
                    ctx.fill(p, with: .color(.white.opacity(0.85)))
                }
            }
            dz += dash
        }

        // Faros de tu carrito sobre el asfalto.
        if !engine.crashed {
            let base = project(x: engine.playerX, z: CarritosEngine.playerZ + 1.5, width: size.width)
            let far = project(x: engine.playerX, z: CarritosEngine.playerZ + 34, width: size.width)
            let kb = s(CarritosEngine.playerZ + 1.5), kf = s(CarritosEngine.playerZ + 34)
            var beam = Path()
            beam.move(to: CGPoint(x: base.x - 0.3 * laneWidth * kb, y: base.y))
            beam.addLine(to: CGPoint(x: base.x + 0.3 * laneWidth * kb, y: base.y))
            beam.addLine(to: CGPoint(x: far.x + 0.9 * laneWidth * kf, y: far.y))
            beam.addLine(to: CGPoint(x: far.x - 0.9 * laneWidth * kf, y: far.y))
            beam.closeSubpath()
            ctx.fill(beam, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFF3B0).opacity(0.28), .clear]),
                                                 startPoint: base, endPoint: far))
        }
    }

    // MARK: Objetos

    private enum Thing {
        case car(CarritosEngine.Car)
        case coin(CarritosEngine.Coin)
        case lamp(side: Double, z: Double)
        case player
    }

    private func drawObjects(_ ctx: GraphicsContext, size: CGSize) {
        var things: [(Double, Thing)] = []
        for c in engine.cars where c.z > -6 && c.z < CarritosEngine.spawnZ + 10 { things.append((c.z, .car(c))) }
        for c in engine.coins where c.z > -2 { things.append((c.z, .coin(c))) }
        let spacing = 24.0
        let off = engine.distance.truncatingRemainder(dividingBy: spacing)
        var z = spacing - off
        var alt = Int((engine.distance / spacing).rounded(.down))
        while z < CarritosEngine.spawnZ {
            things.append((z, .lamp(side: alt % 2 == 0 ? -1 : 1, z: z)))
            z += spacing
            alt += 1
        }
        things.append((CarritosEngine.playerZ, .player))
        things.sort { $0.0 > $1.0 }

        for (_, thing) in things {
            switch thing {
            case .car(let c): drawCar(ctx, x: c.x, z: c.z, color: c.color, truck: c.truck, size: size, isPlayer: false)
            case .coin(let c): drawCoin(ctx, c, size: size)
            case .lamp(let side, let z): drawLamp(ctx, side: side, z: z, size: size)
            case .player: drawCar(ctx, x: engine.playerX, z: CarritosEngine.playerZ, color: engine.playerColor, truck: false, size: size, isPlayer: true)
            }
        }
    }

    private func drawCar(_ ctx: GraphicsContext, x: Double, z: Double, color: Color, truck: Bool, size: CGSize, isPlayer: Bool) {
        let p = project(x: x, z: z, width: size.width)
        let k = s(z)
        let w = laneWidth * k * (truck ? 0.82 : 0.74)
        let h = w * (truck ? 0.95 : 0.58)
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        if isPlayer && !engine.crashed { c.rotate(by: .radians(engine.tilt * 0.12)) }
        if isPlayer && engine.crashed {
            let t = engine.time - engine.crashTime
            c.rotate(by: .radians(sin(t * 30) * 0.08 * max(0, 1 - t)))
        }

        // Sombra.
        c.fill(Path(ellipseIn: CGRect(x: -w * 0.6, y: -h * 0.12, width: w * 1.2, height: h * 0.26)), with: .color(.black.opacity(0.5)))

        if truck {
            let box = CGRect(x: -w / 2, y: -h, width: w, height: h * 0.86)
            c.fill(Path(roundedRect: box, cornerRadius: w * 0.05), with: .linearGradient(
                Gradient(colors: [Color(hex: 0xD9DCE6), Color(hex: 0x8D92A3)]), startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY)))
            c.fill(Path(CGRect(x: box.minX, y: box.minY + box.height * 0.42, width: box.width, height: box.height * 0.14)), with: .color(color))
            c.stroke(Path(CGRect(x: -1, y: box.minY + 3, width: 2, height: box.height - 6)), with: .color(.black.opacity(0.25)), lineWidth: max(1, w * 0.01))
        } else {
            // Techo y cristal trasero.
            let roof = CGRect(x: -w * 0.36, y: -h, width: w * 0.72, height: h * 0.5)
            c.fill(Path(roundedRect: roof, cornerRadius: w * 0.12), with: .color(color.opacity(0.9)))
            c.fill(Path(roundedRect: roof.insetBy(dx: w * 0.05, dy: h * 0.07), cornerRadius: w * 0.08), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x9FD8FF).opacity(0.85), Color(hex: 0x1B2340)]),
                startPoint: CGPoint(x: 0, y: roof.minY), endPoint: CGPoint(x: 0, y: roof.maxY)))
            // Carrocería.
            let body = CGRect(x: -w / 2, y: -h * 0.6, width: w, height: h * 0.5)
            c.fill(Path(roundedRect: body, cornerRadius: w * 0.1), with: .linearGradient(
                Gradient(colors: [color, color.opacity(0.65)]), startPoint: CGPoint(x: 0, y: body.minY), endPoint: CGPoint(x: 0, y: body.maxY)))
            c.fill(Path(roundedRect: CGRect(x: body.minX + w * 0.04, y: body.minY + 1, width: body.width - w * 0.08, height: max(1, h * 0.06)), cornerRadius: 1), with: .color(.white.opacity(0.35)))
        }
        // Llantas.
        let tireW = w * 0.16, tireH = h * 0.2
        for side in [-1.0, 1.0] as [CGFloat] {
            c.fill(Path(roundedRect: CGRect(x: side * (w / 2 - tireW * 0.6) - tireW / 2, y: -h * 0.16, width: tireW, height: tireH), cornerRadius: tireW * 0.25), with: .color(Color(hex: 0x0D0E14)))
        }
        // Defensa, placa y calaveras.
        let bumperY = -h * (truck ? 0.2 : 0.16)
        c.fill(Path(roundedRect: CGRect(x: -w * 0.48, y: bumperY - h * 0.05, width: w * 0.96, height: h * 0.1), cornerRadius: 2), with: .color(Color(hex: 0x15161D)))
        c.fill(Path(CGRect(x: -w * 0.1, y: bumperY - h * 0.14, width: w * 0.2, height: h * 0.08)), with: .color(Color(hex: 0xF2F2E6)))
        let lightY = truck ? -h * 0.3 : -h * 0.5
        for side in [-1.0, 1.0] as [CGFloat] {
            let r = CGRect(x: side > 0 ? w * 0.28 : -w * 0.46, y: lightY, width: w * 0.18, height: max(2, h * 0.1))
            c.fill(Path(r.insetBy(dx: -w * 0.04, dy: -h * 0.05)), with: .color(Color(hex: 0xFF2244).opacity(0.35)))
            c.fill(Path(r), with: .color(Color(hex: 0xFF3B5C)))
        }
        if isPlayer && engine.speed > 90 && !engine.crashed {
            let flick = CGFloat(0.6 + 0.4 * sin(engine.time * 50))
            c.fill(Path(ellipseIn: CGRect(x: w * 0.25, y: -h * 0.08, width: w * 0.12, height: h * 0.18 * flick)), with: .color(Color(hex: 0x38D6FF).opacity(0.8)))
        }
    }

    private func drawCoin(_ ctx: GraphicsContext, _ coin: CarritosEngine.Coin, size: CGSize) {
        let k = s(coin.z)
        let p = project(x: coin.x, z: coin.z, width: size.width)
        let r = laneWidth * k * 0.2
        let spin = abs(cos(engine.time * 4 + coin.z * 0.2))
        let center = CGPoint(x: p.x, y: p.y - r * 1.6)
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.7, y: p.y - r * 0.15, width: r * 1.4, height: r * 0.3)), with: .color(.black.opacity(0.35)))
        ctx.drawLayer { l in
            l.addFilter(.shadow(color: Theme.accent, radius: max(2, r * 0.6)))
            l.fill(Path(ellipseIn: CGRect(x: center.x - r * CGFloat(spin), y: center.y - r, width: 2 * r * CGFloat(max(0.15, spin)), height: r * 2)), with: .color(Color(hex: 0xFFC733)))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.55 * CGFloat(spin), y: center.y - r * 0.55, width: 1.1 * r * CGFloat(max(0.15, spin)), height: r * 1.1)), with: .color(Color(hex: 0xFFE89A)))
    }

    private func drawLamp(_ ctx: GraphicsContext, side: Double, z: Double, size: CGSize) {
        let k = s(z)
        let edge = Double(CarritosEngine.lanes) / 2 + 0.9
        let base = project(x: side * edge, z: z, width: size.width)
        let height = laneWidth * k * 2.1
        let top = CGPoint(x: base.x, y: base.y - height)
        let armEnd = CGPoint(x: top.x - CGFloat(side) * laneWidth * k * 0.5, y: top.y)
        var pole = Path()
        pole.move(to: base); pole.addLine(to: top); pole.addLine(to: armEnd)
        ctx.stroke(pole, with: .color(Color(hex: 0x5B4A7A)), lineWidth: max(1, 5 * k))
        let glowColor = side < 0 ? Color(hex: 0xFF5CC8) : Color(hex: 0x38D6FF)
        let r = max(1.5, 7 * k)
        ctx.fill(Path(ellipseIn: CGRect(x: armEnd.x - r * 3, y: armEnd.y - r * 3, width: r * 6, height: r * 6)), with: .color(glowColor.opacity(0.18)))
        ctx.fill(Path(ellipseIn: CGRect(x: armEnd.x - r, y: armEnd.y - r, width: r * 2, height: r * 2)), with: .color(.white))
    }

    // MARK: Efectos

    private func drawEffects(_ ctx: GraphicsContext, size: CGSize) {
        // Líneas de velocidad.
        if engine.speed > 75 && !engine.crashed {
            let amount = min(1, (engine.speed - 75) / 45)
            var rng = SoloArcadeRandom(seed: UInt64(Int(engine.time * 20) & 0xFFFF))
            for _ in 0..<Int(10 * amount) {
                let leftSide = Bool.random(using: &rng)
                let x = leftSide ? CGFloat.random(in: 0...60, using: &rng) : CGFloat.random(in: size.width - 60...size.width, using: &rng)
                let y = CGFloat.random(in: horizon + 60...bottom, using: &rng)
                let len = CGFloat.random(in: 20...60, using: &rng)
                var p = Path()
                p.move(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x + (leftSide ? -len * 0.4 : len * 0.4), y: y + len))
                ctx.stroke(p, with: .color(.white.opacity(0.25 * amount)), lineWidth: 1.5)
            }
        }

        let playerP = project(x: engine.playerX, z: CarritosEngine.playerZ, width: size.width)
        for popup in engine.popups {
            let t = engine.time - popup.born
            var c = ctx
            c.opacity = max(0, 1 - t / 1.1)
            c.draw(Text(popup.text).font(.system(size: 20, weight: .black, design: .rounded)).foregroundColor(popup.color),
                   at: CGPoint(x: playerP.x, y: playerP.y - 90 - CGFloat(t) * 50))
        }

        if engine.crashed {
            let t = engine.time - engine.crashTime
            let c = CGPoint(x: playerP.x, y: playerP.y - 30)
            var rng = SoloArcadeRandom(seed: 5)
            for _ in 0..<26 {
                let a = Double.random(in: 0..<(2 * .pi), using: &rng)
                let v = CGFloat.random(in: 60...200, using: &rng)
                let d = v * CGFloat(t)
                let p = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d + CGFloat(t * t) * 140)
                let r = CGFloat.random(in: 2...4, using: &rng) * CGFloat(max(0, 1 - t))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Bool.random(using: &rng) ? Theme.accent : Color(hex: 0xFF5C3D)))
            }
            if t < 0.15 {
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.6 * (1 - t / 0.15))))
            }
            if t > 0.3 {
                SoloArcadeDraw.banner(ctx, at: CGPoint(x: size.width / 2, y: horizon + 70), title: "¡Choque!", size: 40, color: Color(hex: 0xFF4D5E))
            }
        } else if engine.time < 2.2 {
            var c = ctx
            c.opacity = min(1, (2.2 - engine.time) / 0.5)
            SoloArcadeDraw.banner(c, at: CGPoint(x: size.width / 2, y: horizon + 80), title: "¡Arranca!", subtitle: "Toca izquierda o derecha", size: 34, color: Theme.accent)
        }
    }
}
