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
    private(set) var mallet = [CGPoint.zero, CGPoint.zero]
    private var malletVel = [CGVector.zero, CGVector.zero]
    private var lastTime: Date?
    private var resumeAt: Date?
    private var goalFlash: (player: Int, at: Date)?
    /// Chispas de golpes y puntos, en coordenadas de pantalla.
    private let fx = Chispas()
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
        // Tras una pausa, el saque espera lo que le faltaba.
        if let lastTime, now.timeIntervalSince(lastTime) > 0.25 {
            resumeAt = resumeAt?.addingTimeInterval(now.timeIntervalSince(lastTime))
        }
        let dt = CGFloat(min(max(now.timeIntervalSince(lastTime ?? now), 0), 1.0 / 30.0))
        lastTime = now
        fx.avanza(Double(dt))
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
        if puck.y < r + rail { puck.y = r + rail; puckVel.dy = abs(puckVel.dy) * 0.92; railHit() }
        if puck.y > W - r - rail { puck.y = W - r - rail; puckVel.dy = -abs(puckVel.dy) * 0.92; railHit() }

        let inMouth = abs(puck.y - W / 2) < goalWidth / 2 - r * 0.3
        if puck.x < r + rail {
            if inMouth {
                if puck.x < -r { goal(by: 1, now: now) }
            } else {
                puck.x = r + rail; puckVel.dx = abs(puckVel.dx) * 0.92; railHit()
            }
        }
        if puck.x > L - r - rail {
            if inMouth {
                if puck.x > L + r { goal(by: 0, now: now) }
            } else {
                puck.x = L - r - rail; puckVel.dx = -abs(puckVel.dx) * 0.92; railHit()
            }
        }
    }

    private func railHit() {
        // Un disco casi quieto contra la orilla no hace ruido.
        guard hypot(puckVel.dx, puckVel.dy) > W * 0.25 else { return }
        Haptics.selection()
        Sonido.play(.pared, notas: 5)
        fx.estallido(en: toScreen(puck), color: Arcade.cyan, cantidad: 5, velocidad: 100)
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
            let force = min(1, -along / (W * 2.5))
            if force > 0.06 {
                Haptics.hit()
                Sonido.play(.rebote, notas: Int(force * 10) - 3)
                let contact = CGPoint(x: m.x + n.dx * malletRadius, y: m.y + n.dy * malletRadius)
                fx.estallido(en: toScreen(contact), color: players[i].color, cantidad: 4 + Int(force * 18), velocidad: 110 + force * 200)
                if force > 0.8 { Impacto.golpe(.leve) }
            }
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
        let mouth = toScreen(CGPoint(x: scorer == 0 ? L : 0, y: W / 2))
        fx.estallido(en: mouth, color: players[scorer].color, cantidad: 48, velocidad: 400, lado: 7, vida: 0.8)
        fx.onda(en: mouth, color: players[scorer].color, radio: 100)
        Impacto.golpe(.fuerte, color: players[scorer].color)
        Sonido.play(.gol)
        if scores[scorer] >= Self.winningScore {
            isOver = true
            onGameOver?(scorer, scores)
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
            // El dedo es de quien empezó a tocar en su mitad, aunque después cruce el centro.
            target[toField(t.began).x < L / 2 ? 0 : 1] = toField(t.location)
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

    /// Mesa, disco y mazos (va pixelado).
    func draw(_ ctx: GraphicsContext, size: CGSize, now: Date) {
        guard L > 0 else { return }
        let full = CGRect(origin: .zero, size: size)
        func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }
        ctx.fill(Path(full), with: .color(.black))

        // Línea central, círculo y áreas
        var center = Path()
        center.move(to: toScreen(CGPoint(x: L / 2, y: 0)))
        center.addLine(to: toScreen(CGPoint(x: L / 2, y: W)))
        ctx.stroke(center, with: .color(Arcade.red), lineWidth: 4)
        ctx.stroke(circle(toScreen(CGPoint(x: L / 2, y: W / 2)), W * 0.18), with: .color(Arcade.red), lineWidth: 4)
        for i in 0..<2 {
            let g = toScreen(CGPoint(x: i == 0 ? 0 : L, y: W / 2))
            ctx.stroke(circle(g, goalWidth * 0.62), with: .color(Arcade.blue), lineWidth: 4)
        }

        // Bordes y arcos
        ctx.stroke(Path(full.insetBy(dx: rail / 2, dy: rail / 2)), with: .color(Arcade.blue), lineWidth: rail)
        for i in 0..<2 {
            let u0: CGFloat = i == 0 ? 0 : L
            var mouth = Path()
            mouth.move(to: toScreen(CGPoint(x: u0, y: W / 2 - goalWidth / 2)))
            mouth.addLine(to: toScreen(CGPoint(x: u0, y: W / 2 + goalWidth / 2)))
            let flashing = goalFlash.map {
                let t = now.timeIntervalSince($0.at)
                return $0.player != i && t < 0.9 && Int(t * 10) % 2 == 0
            } ?? false
            ctx.stroke(mouth, with: .color(.black), style: StrokeStyle(lineWidth: rail * 2.6))
            ctx.stroke(mouth, with: .color(flashing ? .white : players[i].color), style: StrokeStyle(lineWidth: rail * 1.8))
        }

        // Disco con estela
        let r = puckRadius
        for (k, p) in trail.enumerated() where k % 2 == 0 {
            let s = r * CGFloat(0.2 + 0.4 * Double(k + 1) / Double(trail.count + 1))
            ctx.fill(circle(toScreen(p), s), with: .color(Arcade.orange))
        }
        let ps = toScreen(puck)
        ctx.fill(circle(ps, r), with: .color(Arcade.yellow))
        ctx.fill(circle(ps, r * 0.45), with: .color(.black))

        // Mazos
        for i in 0..<2 {
            let m = toScreen(mallet[i])
            let R = malletRadius
            ctx.fill(circle(m, R), with: .color(hitGlow[i] > 0.5 ? .white : players[i].color))
            ctx.fill(circle(m, R * 0.66), with: .color(.black))
            ctx.fill(circle(m, R * 0.46), with: .color(players[i].color))
            ctx.fill(circle(m, R * 0.2), with: .color(.white))
        }
        fx.dibuja(ctx)
    }

    /// Marcadores y avisos (van nítidos).
    func drawText(_ ctx: GraphicsContext, size: CGSize, now: Date) {
        guard L > 0 else { return }
        for i in 0..<2 {
            var c = ctx
            // A un lado: en el centro tapaba el disco al sacar.
            let right = (i == 0) != horizontal
            let p = toScreen(CGPoint(x: i == 0 ? L * 0.3 : L * 0.7, y: right ? W * 0.84 : W * 0.16))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: textRotation(i))
            c.arcadeText("\(scores[i])", size: min(W * 0.2, 100), color: players[i].color.opacity(0.4), at: .zero)
        }
        // Aviso de saque / gol
        if let resume = resumeAt, !isOver, now < resume {
            for i in 0..<2 {
                var c = ctx
                let p = toScreen(CGPoint(x: i == 0 ? L / 2 - 34 : L / 2 + 34, y: W / 2))
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: textRotation(i))
                let text = goalFlash != nil ? (goalFlash!.player == i ? "¡GOL!" : "Te toca") : "¡Listos!"
                c.arcadeText(text, size: 27, color: Arcade.yellow, at: .zero)
            }
        }
    }

    private func textRotation(_ i: Int) -> Angle {
        if horizontal { return .degrees(i == 0 ? 90 : -90) }
        return .degrees(i == 0 ? 0 : 180)
    }
}
