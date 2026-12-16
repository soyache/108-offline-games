import SwiftUI

/// Física y dibujo del Air Hockey.
///
/// Igual que Ping Pong: coordenadas de mesa con `u` a lo largo (0 = arco del jugador 0)
/// y `v` a lo ancho, para que sirva con la mesa vertical u horizontal.
@MainActor
final class AirHockeyEngine {
    nonisolated static let winningScore = 7

    let players: [Player]
    private(set) var scores = [0, 0]
    private(set) var isOver = false

    var onGameOver: ((Int, [Int]) -> Void)?
    var touches: [TouchPoint] = []

    // Geometría
    private var L: CGFloat = 0
    private var W: CGFloat = 0
    private var horizontal = false

    // Estado (en unidades de mesa)
    private var puck = CGPoint.zero
    private var puckVel = CGVector.zero
    private var mallet = [CGPoint.zero, CGPoint.zero]
    private var malletVel = [CGVector.zero, CGVector.zero]
    private var lastTime: Date?
    private var resumeAt: Date?
    private var goalFlash: (player: Int, at: Date)?
    private var hitGlow: [Double] = [0, 0]
    private var botJitter: [CGFloat] = [0, 0]
    private var trail: [CGPoint] = []

    init(players: [Player], firstServeTo: Int) {
        self.players = players
        self.serveTo = firstServeTo
    }

    private var serveTo: Int

    // MARK: Medidas

    private var puckRadius: CGFloat { W * 0.05 }
    private var malletRadius: CGFloat { W * 0.085 }
    private var goalWidth: CGFloat { W * 0.4 }
    private var maxPuckSpeed: CGFloat { L * 2.6 }
    private var rail: CGFloat { max(6, W * 0.02) }

    // MARK: Coordenadas

    private func toScreen(_ p: CGPoint) -> CGPoint {
        horizontal ? p : CGPoint(x: p.y, y: L - p.x)
    }

    private func toField(_ p: CGPoint) -> CGPoint {
        horizontal ? p : CGPoint(x: L - p.y, y: p.x)
    }

    // MARK: Simulación

    func step(now: Date, size: CGSize) {
        updateGeometry(size)
        guard L > 0, W > 0 else { return }
        if lastTime == nil {
            mallet = [CGPoint(x: L * 0.12, y: W / 2), CGPoint(x: L * 0.88, y: W / 2)]
            placePuck(for: serveTo)
            resumeAt = now.addingTimeInterval(1.0)
        }
        let dt = CGFloat(min(max(now.timeIntervalSince(lastTime ?? now), 0), 1.0 / 30.0))
        lastTime = now
        guard !isOver, dt > 0 else { return }

        hitGlow = hitGlow.map { max(0, $0 - Double(dt) * 3) }
        moveMallets(dt, frozen: resumeAt.map { now < $0 } ?? false)
        if let r = resumeAt {
            if now < r { return }
            resumeAt = nil
        }

        // Subpasos para que el disco no atraviese las paletas.
        let substeps = 4
        let h = dt / CGFloat(substeps)
        for _ in 0..<substeps {
            puck.x += puckVel.dx * h
            puck.y += puckVel.dy * h
            for i in 0..<2 { collide(mallet: i) }
            walls(now: now)
            if resumeAt != nil || isOver { break }
        }
        // Fricción del aire (muy poca).
        let f = pow(0.72, dt)
        puckVel = CGVector(dx: puckVel.dx * f, dy: puckVel.dy * f)
        trail.append(puck)
        if trail.count > 8 { trail.removeFirst() }
    }

    private func updateGeometry(_ size: CGSize) {
        let newHorizontal = size.width > size.height
        let newL = max(size.width, size.height)
        let newW = min(size.width, size.height)
        guard newL != L || newW != W || newHorizontal != horizontal else { return }
        if L > 0, W > 0 {
            let su = newL / L, sv = newW / W
            puck = CGPoint(x: puck.x * su, y: puck.y * sv)
            puckVel = CGVector(dx: puckVel.dx * su, dy: puckVel.dy * sv)
            mallet = mallet.map { CGPoint(x: $0.x * su, y: $0.y * sv) }
            trail.removeAll()
        }
        L = newL; W = newW; horizontal = newHorizontal
    }

    /// El disco aparece en el lado de quien recibió el gol (o del que saca al inicio).
    private func placePuck(for player: Int) {
        puck = CGPoint(x: player == 0 ? L * 0.3 : L * 0.7, y: W / 2)
        puckVel = .zero
        trail.removeAll()
    }

    private func walls(now: Date) {
        let r = puckRadius
        if puck.y < r + rail { puck.y = r + rail; puckVel.dy = abs(puckVel.dy) * 0.92; Haptics.selection() }
        if puck.y > W - r - rail { puck.y = W - r - rail; puckVel.dy = -abs(puckVel.dy) * 0.92; Haptics.selection() }

        let inMouth = abs(puck.y - W / 2) < goalWidth / 2 - r * 0.3
        if puck.x < r + rail {
            if inMouth {
                if puck.x < -r { goal(by: 1, now: now) }
            } else {
                puck.x = r + rail; puckVel.dx = abs(puckVel.dx) * 0.92
            }
        }
        if puck.x > L - r - rail {
            if inMouth {
                if puck.x > L + r { goal(by: 0, now: now) }
            } else {
                puck.x = L - r - rail; puckVel.dx = -abs(puckVel.dx) * 0.92
            }
        }
    }

    private func collide(mallet i: Int) {
        let m = mallet[i]
        let dx = puck.x - m.x, dy = puck.y - m.y
        let dist = hypot(dx, dy)
        let minDist = puckRadius + malletRadius
        guard dist < minDist, dist > 0.001 else { return }
        let n = CGVector(dx: dx / dist, dy: dy / dist)
        // Sacar el disco de la paleta.
        puck = CGPoint(x: m.x + n.dx * minDist, y: m.y + n.dy * minDist)
        // Rebote con la velocidad relativa (la paleta es "infinitamente pesada").
        let rel = CGVector(dx: puckVel.dx - malletVel[i].dx, dy: puckVel.dy - malletVel[i].dy)
        let along = rel.dx * n.dx + rel.dy * n.dy
        if along < 0 {
            let e: CGFloat = 0.9
            puckVel.dx -= (1 + e) * along * n.dx
            puckVel.dy -= (1 + e) * along * n.dy
            hitGlow[i] = 1
            Haptics.hit()
            refreshJitter()
        }
        let speed = hypot(puckVel.dx, puckVel.dy)
        if speed > maxPuckSpeed {
            puckVel = CGVector(dx: puckVel.dx / speed * maxPuckSpeed, dy: puckVel.dy / speed * maxPuckSpeed)
        }
    }

    private func goal(by scorer: Int, now: Date) {
        scores[scorer] += 1
        goalFlash = (scorer, now)
        Haptics.thud()
        if scores[scorer] >= Self.winningScore {
            isOver = true
            let final = scores
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(800))
                self?.onGameOver?(scorer, final)
            }
            return
        }
        placePuck(for: 1 - scorer)
        resumeAt = now.addingTimeInterval(1.0)
    }

    // MARK: Paletas

    /// Límites de la paleta de cada jugador: su mitad, sin cruzar la línea central.
    private func clampMallet(_ p: CGPoint, _ i: Int) -> CGPoint {
        let R = malletRadius
        let minU = i == 0 ? R + rail : L / 2 + R * 0.25
        let maxU = i == 0 ? L / 2 - R * 0.25 : L - R - rail
        return CGPoint(x: min(maxU, max(minU, p.x)), y: min(W - R - rail, max(R + rail, p.y)))
    }

    private func moveMallets(_ dt: CGFloat, frozen: Bool) {
        var target: [CGPoint?] = [nil, nil]
        for t in touches {
            let f = toField(t.location)
            target[f.x < L / 2 ? 0 : 1] = f
        }
        for i in 0..<2 {
            let old = mallet[i]
            var next = old
            if let d = players[i].botDifficulty {
                let goalPoint = frozen ? home(i) : botTarget(i, d)
                let maxMove = botSpeed(d) * W * dt
                let dx = goalPoint.x - old.x, dy = goalPoint.y - old.y
                let len = hypot(dx, dy)
                next = len <= maxMove ? goalPoint : CGPoint(x: old.x + dx / len * maxMove, y: old.y + dy / len * maxMove)
            } else if let t = target[i] {
                // Sigue al dedo, con un tope de velocidad para que la física no "explote".
                let maxMove = W * 6 * dt
                let dx = t.x - old.x, dy = t.y - old.y
                let len = hypot(dx, dy)
                next = len <= maxMove ? t : CGPoint(x: old.x + dx / len * maxMove, y: old.y + dy / len * maxMove)
            }
            next = clampMallet(next, i)
            malletVel[i] = dt > 0 ? CGVector(dx: (next.x - old.x) / dt, dy: (next.y - old.y) / dt) : .zero
            mallet[i] = next
        }
    }

    // MARK: Computadora

    private func botSpeed(_ d: BotDifficulty) -> CGFloat {
        switch d {
        case .easy: 1.1
        case .medium: 1.9
        case .hard: 3.0
        }
    }

    private func refreshJitter() {
        for i in 0..<2 {
            guard let d = players[i].botDifficulty else { continue }
            let spread: CGFloat = switch d {
            case .easy: 0.5
            case .medium: 0.25
            case .hard: 0.08
            }
            botJitter[i] = CGFloat.random(in: -spread...spread) * malletRadius
        }
    }

    /// Posición de espera: frente a su arco.
    private func home(_ i: Int) -> CGPoint {
        CGPoint(x: own(i, L * 0.1), y: W / 2)
    }

    /// Convierte una distancia "desde mi arco" a `u` real.
    private func own(_ i: Int, _ u: CGFloat) -> CGFloat { i == 0 ? u : L - u }

    private func botTarget(_ i: Int, _ d: BotDifficulty) -> CGPoint {
        // Todo en "mi perspectiva": mi arco en u = 0.
        let pu = own(i, puck.x)
        let pv = puck.y
        let vu = i == 0 ? puckVel.dx : -puckVel.dx
        let R = malletRadius, r = puckRadius
        let me = CGPoint(x: own(i, mallet[i].x), y: mallet[i].y)
        let inMyHalf = pu < L / 2 + r

        var t: CGPoint
        if !inMyHalf {
            // Esperar en defensa, siguiendo un poco el disco.
            let follow: CGFloat = d == .easy ? 0.3 : 0.6
            t = CGPoint(x: L * 0.12, y: W / 2 + (pv - W / 2) * follow)
        } else if vu < -L * 0.5 && d != .easy && pu > L * 0.2 {
            // Viene rápido hacia mi arco: ponerse entre el disco y el centro del arco.
            let k: CGFloat = 0.35
            t = CGPoint(x: max(R * 1.2, pu * k), y: W / 2 + (pv - W / 2) * k)
        } else if me.x < pu - r {
            // Estoy detrás del disco: golpearlo hacia el arco rival (centro con algo de ángulo).
            let aimV = W / 2 + botJitter[i] * 2
            let dirU = L - pu, dirV = aimV - pv
            let len = max(1, hypot(dirU, dirV))
            t = CGPoint(x: pu + dirU / len * r * 1.2, y: pv + dirV / len * r * 1.2)
        } else {
            // El disco quedó detrás: rodearlo por el lado libre.
            let side: CGFloat = pv > W / 2 ? -1 : 1
            t = CGPoint(x: pu - (R + r) * 1.3, y: pv + side * (R + r) * 0.9)
        }
        t.y += botJitter[i]
        return CGPoint(x: own(i, t.x), y: t.y)
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext, size: CGSize, now: Date) {
        guard L > 0 else { return }
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(Path(roundedRect: full, cornerRadius: 26), with: .linearGradient(
            Gradient(colors: [Color(hex: 0x0D2B52), Color(hex: 0x081A33)]),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        // Agujeros de aire
        let spacing = max(16, W / 14)
        var holes = Path()
        var u = spacing / 2
        while u < L {
            var v = spacing / 2
            while v < W {
                let p = toScreen(CGPoint(x: u, y: v))
                holes.addEllipse(in: CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2))
                v += spacing
            }
            u += spacing
        }
        ctx.fill(holes, with: .color(.white.opacity(0.08)))

        // Líneas: centro, círculo central, áreas
        let lineColor = Color.white.opacity(0.25)
        var center = Path()
        center.move(to: toScreen(CGPoint(x: L / 2, y: 0)))
        center.addLine(to: toScreen(CGPoint(x: L / 2, y: W)))
        ctx.stroke(center, with: .color(Color(hex: 0xFF4D5E).opacity(0.6)), lineWidth: 3)
        let cc = toScreen(CGPoint(x: L / 2, y: W / 2))
        let cr = W * 0.18
        ctx.stroke(Path(ellipseIn: CGRect(x: cc.x - cr, y: cc.y - cr, width: cr * 2, height: cr * 2)), with: .color(lineColor), lineWidth: 3)
        for i in 0..<2 {
            let g = toScreen(CGPoint(x: i == 0 ? 0 : L, y: W / 2))
            let ar = goalWidth * 0.62
            ctx.stroke(Path(ellipseIn: CGRect(x: g.x - ar, y: g.y - ar, width: ar * 2, height: ar * 2)), with: .color(players[i].color.opacity(0.45)), lineWidth: 3)
        }

        // Bordes y arcos
        ctx.stroke(Path(roundedRect: full.insetBy(dx: rail / 2, dy: rail / 2), cornerRadius: 24), with: .color(.white.opacity(0.35)), lineWidth: rail)
        for i in 0..<2 {
            let u0: CGFloat = i == 0 ? 0 : L
            var mouth = Path()
            mouth.move(to: toScreen(CGPoint(x: u0, y: W / 2 - goalWidth / 2)))
            mouth.addLine(to: toScreen(CGPoint(x: u0, y: W / 2 + goalWidth / 2)))
            let flashing = goalFlash.map { $0.player != i && now.timeIntervalSince($0.at) < 0.9 } ?? false
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: players[i].color, radius: flashing ? 18 : 8))
                layer.stroke(mouth, with: .color(flashing ? .white : players[i].color), style: StrokeStyle(lineWidth: rail * 1.6, lineCap: .round))
            }
        }

        // Marcadores
        for i in 0..<2 {
            var c = ctx
            let p = toScreen(CGPoint(x: i == 0 ? L * 0.3 : L * 0.7, y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: textRotation(i))
            c.draw(Text("\(scores[i])")
                .font(.system(size: min(W * 0.3, 150), weight: .heavy, design: .rounded))
                .foregroundStyle(players[i].color.opacity(0.22)), at: .zero)
        }

        // Disco con estela
        let r = puckRadius
        for (k, p) in trail.enumerated() {
            let a = Double(k + 1) / Double(trail.count + 1) * 0.25
            let s = toScreen(p)
            ctx.fill(Path(ellipseIn: CGRect(x: s.x - r, y: s.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(a)))
        }
        let ps = toScreen(puck)
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(0.6), radius: 6, y: 3))
            layer.fill(Path(ellipseIn: CGRect(x: ps.x - r, y: ps.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: 0x1C1F26)))
        }
        ctx.stroke(Path(ellipseIn: CGRect(x: ps.x - r * 0.8, y: ps.y - r * 0.8, width: r * 1.6, height: r * 1.6)), with: .color(Color(hex: 0xFFC733)), lineWidth: max(2, r * 0.15))

        // Paletas
        for i in 0..<2 {
            let m = toScreen(mallet[i])
            let R = malletRadius
            let color = players[i].color
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: color.opacity(0.5 + 0.5 * hitGlow[i]), radius: 10 + 14 * hitGlow[i]))
                layer.fill(Path(ellipseIn: CGRect(x: m.x - R, y: m.y - R, width: R * 2, height: R * 2)), with: .radialGradient(
                    Gradient(colors: [color, color.opacity(0.7)]), center: m, startRadius: 0, endRadius: R))
            }
            ctx.stroke(Path(ellipseIn: CGRect(x: m.x - R * 0.62, y: m.y - R * 0.62, width: R * 1.24, height: R * 1.24)), with: .color(.white.opacity(0.35)), lineWidth: 2)
            let kr = R * 0.38
            ctx.fill(Path(ellipseIn: CGRect(x: m.x - kr, y: m.y - kr, width: kr * 2, height: kr * 2)), with: .color(.white.opacity(0.85)))
        }

        // Aviso de saque / gol
        if let resume = resumeAt, !isOver, now < resume {
            for i in 0..<2 {
                var c = ctx
                let p = toScreen(CGPoint(x: i == 0 ? L * 0.38 : L * 0.62, y: W / 2))
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: textRotation(i))
                let text = goalFlash != nil ? (goalFlash!.player == i ? "¡GOL!" : "Te toca") : "¡Listos!"
                c.draw(Text(text)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9)), at: .zero)
            }
        }
    }

    private func textRotation(_ i: Int) -> Angle {
        if horizontal { return .degrees(i == 0 ? 90 : -90) }
        return .degrees(i == 0 ? 0 : 180)
    }
}
