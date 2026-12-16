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

    /// Centro del carrito del jugador en la cancha.
    static func playerPoint(_ engine: CarritosEngine) -> CGPoint {
        let p = CarritosRenderer(engine: engine).project(x: engine.playerX, z: CarritosEngine.playerZ, width: engine.fieldSize.width)
        return CGPoint(x: p.x, y: p.y - 30)
    }

    func draw(_ ctx: GraphicsContext, size: CGSize) {
        drawSky(ctx, size: size)
        drawRoad(ctx, size: size)
        drawObjects(ctx, size: size)
        drawEffects(ctx, size: size)
    }

    // MARK: Cielo

    private func drawSky(_ ctx: GraphicsContext, size: CGSize) {
        // Cielo en franjas planas (sin degradados), como las pantallas de 8 bits.
        let bands: [UInt32] = [0x000000, 0x07031A, 0x120530, 0x2A0B4A, 0x4A0E5E, 0x7A1464, 0xB0206A, 0xFF2E4D, 0xFF9D00]
        for (k, hex) in bands.enumerated() {
            // Las franjas de abajo son más delgadas: da sensación de profundidad.
            let y0 = horizon * pow(CGFloat(k) / CGFloat(bands.count), 0.7)
            let y1 = horizon * pow(CGFloat(k + 1) / CGFloat(bands.count), 0.7)
            ctx.fill(Path(CGRect(x: 0, y: y0, width: size.width, height: y1 - y0 + 1)), with: .color(Color(hex: hex)))
        }
        var stars = SoloArcadeRandom(seed: 77)
        for _ in 0..<36 {
            let p = CGPoint(x: CGFloat.random(in: 0...size.width, using: &stars), y: CGFloat.random(in: 0...(horizon * 0.45), using: &stars))
            let blink = Int(engine.time * 2 + Double(p.x)) % 9 == 0
            ctx.fill(Retro.square(p, blink ? 3 : 2), with: .color(blink ? Retro.cyan : .white))
        }

        // Sol de franjas: amarillo arriba, naranja y magenta abajo, cortado por rayas negras.
        let sunX = size.width / 2 + CGFloat(curve) * -30
        let sunR: CGFloat = 78
        let sunCenter = CGPoint(x: sunX, y: horizon - 18)
        var sun = ctx
        sun.clip(to: Path(ellipseIn: CGRect(x: sunCenter.x - sunR, y: sunCenter.y - sunR, width: sunR * 2, height: sunR * 2)))
        sun.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: horizon)))
        let sunBands: [Color] = [Retro.yellow, Retro.yellow, Retro.orange, Retro.orange, Retro.red, Retro.magenta]
        for (k, c) in sunBands.enumerated() {
            sun.fill(Path(CGRect(x: sunCenter.x - sunR, y: sunCenter.y - sunR + CGFloat(k) * sunR / 3, width: sunR * 2, height: sunR / 3 + 1)), with: .color(c))
        }
        for k in 0..<6 {
            let y = sunCenter.y - sunR * 0.05 + CGFloat(k) * 11
            sun.fill(Path(CGRect(x: sunCenter.x - sunR, y: y, width: sunR * 2, height: 2 + CGFloat(k))), with: .color(Color(hex: 0x4A0E5E)))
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
        ctx.fill(hills, with: .color(Color(hex: 0x2A0B4A)))
        ctx.stroke(hills, with: .color(Retro.magenta), lineWidth: 2)

        var rng = SoloArcadeRandom(seed: 9)
        var x: CGFloat = -10 + CGFloat(curve) * -18
        while x < size.width + 10 {
            let w = CGFloat.random(in: 12...26, using: &rng)
            let h = CGFloat.random(in: 16...58, using: &rng)
            let away = abs((x + w / 2) - size.width / 2)
            if away > 70 {
                let b = CGRect(x: x, y: horizon - h, width: w, height: h)
                ctx.fill(Path(b), with: .color(.black))
                for wy in stride(from: b.minY + 4, to: b.maxY - 3, by: 6) {
                    for wx in stride(from: b.minX + 3, to: b.maxX - 3, by: 5) where Int.random(in: 0..<3, using: &rng) == 0 {
                        ctx.fill(Path(CGRect(x: wx, y: wy, width: 2, height: 2)), with: .color(Bool.random(using: &rng) ? Retro.yellow : Retro.cyan))
                    }
                }
            }
            x += w + CGFloat.random(in: 1...6, using: &rng)
        }
        ctx.fill(Path(CGRect(x: 0, y: horizon - 1, width: size.width, height: 2)), with: .color(Retro.magenta))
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
            ctx.fill(ground, with: .color(slice.odd ? Color(hex: 0x12052A) : .black))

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
            quad(-half - 0.55, half + 0.55, slice.odd ? Retro.darkBlue : Color(hex: 0x3A0030))
            quad(-half - 0.22, half + 0.22, slice.odd ? Retro.red : .white)
            quad(-half, half, slice.odd ? Retro.darkGray : Color(hex: 0x2A2C3C))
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
                    ctx.fill(p, with: .color(Retro.yellow))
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
            ctx.fill(beam, with: .color(Retro.yellow.opacity(0.14)))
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

        // Sombra dura.
        c.fill(Path(CGRect(x: -w * 0.55, y: -h * 0.06, width: w * 1.1, height: h * 0.14)), with: .color(.black))

        if truck {
            let box = CGRect(x: -w / 2, y: -h, width: w, height: h * 0.86)
            c.fill(Path(box), with: .color(.white))
            c.fill(Path(CGRect(x: box.minX, y: box.midY, width: box.width, height: box.height / 2)), with: .color(Retro.gray))
            c.fill(Path(CGRect(x: box.minX, y: box.minY + box.height * 0.36, width: box.width, height: box.height * 0.16)), with: .color(color))
            c.fill(Path(CGRect(x: -max(1, w * 0.01), y: box.minY + 3, width: max(2, w * 0.02), height: box.height - 6)), with: .color(.black.opacity(0.4)))
        } else {
            // Techo y cristal trasero.
            let roof = CGRect(x: -w * 0.36, y: -h, width: w * 0.72, height: h * 0.5)
            c.fill(Path(roof), with: .color(color))
            c.fill(Path(roof.insetBy(dx: w * 0.05, dy: h * 0.07)), with: .color(Retro.darkBlue))
            c.fill(Path(CGRect(x: roof.minX + w * 0.07, y: roof.minY + h * 0.09, width: w * 0.16, height: max(1, h * 0.06))), with: .color(Retro.cyan))
            // Carrocería: mitad clara, mitad en sombra.
            let body = CGRect(x: -w / 2, y: -h * 0.6, width: w, height: h * 0.5)
            c.fill(Path(body), with: .color(color))
            c.fill(Path(CGRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2)), with: .color(.black.opacity(0.3)))
            c.fill(Path(CGRect(x: body.minX + w * 0.04, y: body.minY + 1, width: body.width - w * 0.08, height: max(1, h * 0.05))), with: .color(.white.opacity(0.7)))
        }
        // Llantas.
        let tireW = w * 0.16, tireH = h * 0.2
        for side in [-1.0, 1.0] as [CGFloat] {
            c.fill(Path(CGRect(x: side * (w / 2 - tireW * 0.6) - tireW / 2, y: -h * 0.16, width: tireW, height: tireH)), with: .color(.black))
        }
        // Defensa, placa y calaveras.
        let bumperY = -h * (truck ? 0.2 : 0.16)
        c.fill(Path(CGRect(x: -w * 0.48, y: bumperY - h * 0.05, width: w * 0.96, height: h * 0.1)), with: .color(Retro.darkGray))
        c.fill(Path(CGRect(x: -w * 0.1, y: bumperY - h * 0.14, width: w * 0.2, height: h * 0.08)), with: .color(.white))
        let lightY = truck ? -h * 0.3 : -h * 0.5
        let on = Int(engine.time * 6 + x) % 2 == 0 || isPlayer
        for side in [-1.0, 1.0] as [CGFloat] {
            let r = CGRect(x: side > 0 ? w * 0.28 : -w * 0.46, y: lightY, width: w * 0.18, height: max(2, h * 0.1))
            c.fill(Path(r), with: .color(on ? Retro.red : Retro.darkRed))
        }
        if isPlayer && engine.speed > 90 && !engine.crashed && Int(engine.time * 20) % 2 == 0 {
            c.fill(Path(CGRect(x: w * 0.25, y: -h * 0.06, width: w * 0.1, height: h * 0.12)), with: .color(Retro.cyan))
        }
    }

    private func drawCoin(_ ctx: GraphicsContext, _ coin: CarritosEngine.Coin, size: CGSize) {
        let k = s(coin.z)
        let p = project(x: coin.x, z: coin.z, width: size.width)
        let r = laneWidth * k * 0.2
        // Gira en 4 cuadros, como un sprite.
        let frame = Int(engine.time * 8 + coin.z) % 4
        let widths: [CGFloat] = [1, 0.6, 0.18, 0.6]
        let ww = r * widths[frame]
        let center = CGPoint(x: p.x, y: p.y - r * 1.6)
        ctx.fill(Path(CGRect(x: p.x - r * 0.6, y: p.y - r * 0.12, width: r * 1.2, height: r * 0.24)), with: .color(.black))
        ctx.fill(Path(CGRect(x: center.x - ww, y: center.y - r, width: ww * 2, height: r * 2)), with: .color(Retro.orange))
        ctx.fill(Path(CGRect(x: center.x - ww * 0.65, y: center.y - r * 0.75, width: ww * 1.3, height: r * 1.5)), with: .color(Retro.yellow))
        if frame == 0 {
            ctx.fill(Path(CGRect(x: center.x - r * 0.12, y: center.y - r * 0.45, width: r * 0.24, height: r * 0.9)), with: .color(Retro.orange))
        }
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
        ctx.stroke(pole, with: .color(Retro.gray), lineWidth: max(1, 4 * k))
        let lampColor = side < 0 ? Retro.magenta : Retro.cyan
        let r = max(1.5, 6 * k)
        ctx.fill(Path(CGRect(x: armEnd.x - r * 1.6, y: armEnd.y - r * 0.6, width: r * 3.2, height: r * 1.6)), with: .color(lampColor))
        ctx.fill(Path(CGRect(x: armEnd.x - r * 0.8, y: armEnd.y, width: r * 1.6, height: r * 0.8)), with: .color(.white))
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
                ctx.stroke(p, with: .color(Retro.cyan.opacity(0.5 * amount)), lineWidth: 2)
            }
        }

        let playerP = project(x: engine.playerX, z: CarritosEngine.playerZ, width: size.width)
        if engine.crashed {
            let t = engine.time - engine.crashTime
            let c = CGPoint(x: playerP.x, y: playerP.y - 30)
            var rng = SoloArcadeRandom(seed: 5)
            for _ in 0..<26 {
                let a = Double.random(in: 0..<(2 * .pi), using: &rng)
                let v = CGFloat.random(in: 60...200, using: &rng)
                let d = v * CGFloat(t)
                let p = CGPoint(x: c.x + CGFloat(cos(a)) * d, y: c.y + CGFloat(sin(a)) * d + CGFloat(t * t) * 140)
                let r = CGFloat.random(in: 3...6, using: &rng) * CGFloat(max(0, 1 - t))
                ctx.fill(Retro.square(p, r), with: .color(Bool.random(using: &rng) ? Retro.yellow : Retro.orange))
            }
            if t < 0.15 {
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.6 * (1 - t / 0.15))))
            }
        }
    }

    /// Textos nítidos (van en la capa sin pixelar).
    func drawText(_ ctx: GraphicsContext, size: CGSize) {
        let playerP = project(x: engine.playerX, z: CarritosEngine.playerZ, width: size.width)
        for popup in engine.popups {
            let t = engine.time - popup.born
            var c = ctx
            c.opacity = max(0, 1 - t / 1.1)
            let at = CGPoint(x: playerP.x, y: playerP.y - 90 - CGFloat(t) * 50)
            c.draw(Text(verbatim: popup.text.uppercased()).font(Retro.font(18)).foregroundColor(.black), at: CGPoint(x: at.x + 2, y: at.y + 2))
            c.draw(Text(verbatim: popup.text.uppercased()).font(Retro.font(18)).foregroundColor(popup.color), at: at)
        }

        if engine.crashed {
            if engine.time - engine.crashTime > 0.3 {
                banner(ctx, "¡Choque!", CGPoint(x: size.width / 2, y: horizon + 70), Retro.red, shade: Retro.yellow)
            }
        } else if engine.time < 2.2 && Int(engine.time * 4) % 2 == 0 || engine.time < 1.2 {
            banner(ctx, "¡Arranca!", CGPoint(x: size.width / 2, y: horizon * 0.3), Retro.yellow, shade: Retro.red, subtitle: "Toca izquierda o derecha")
        }
    }

    /// Letrero con sombra de otro color, como los de las máquinas.
    private func banner(_ ctx: GraphicsContext, _ title: String, _ at: CGPoint, _ color: Color, shade: Color, subtitle: String? = nil) {
        let t = Text(verbatim: title.uppercased()).font(Retro.font(34))
        ctx.draw(t.foregroundColor(shade), at: CGPoint(x: at.x + 3, y: at.y + 3))
        ctx.draw(t.foregroundColor(color), at: at)
        if let subtitle {
            ctx.draw(Text(verbatim: subtitle.uppercased()).font(Retro.font(17)).foregroundColor(.white), at: CGPoint(x: at.x, y: at.y + 34))
        }
    }
}
