import SwiftUI

/// Marcador de Tenis de Mesa: a 7 puntos con ventaja de 2; el saque cambia cada 2 puntos
/// (cada punto cuando van iguales al final).
struct TenisMesaMarcador: Equatable {
    static let meta = 7

    private(set) var puntos = [0, 0]
    let primerSaque: Int

    init(primerSaque: Int) {
        self.primerSaque = primerSaque
    }

    var total: Int { puntos[0] + puntos[1] }

    /// Los dos llegaron a 6: se juega con ventaja de 2.
    var enVentaja: Bool { puntos[0] >= Self.meta - 1 && puntos[1] >= Self.meta - 1 }

    var saca: Int {
        if enVentaja {
            let base = 2 * (Self.meta - 1)
            return (primerSaque + (Self.meta - 1) + (total - base)) % 2
        }
        return (primerSaque + total / 2) % 2
    }

    var ganador: Int? {
        for i in 0..<2 where puntos[i] >= Self.meta && puntos[i] - puntos[1 - i] >= 2 {
            return i
        }
        return nil
    }

    mutating func punto(para i: Int) {
        guard ganador == nil else { return }
        puntos[i] += 1
    }
}

/// Física y dibujo de Tenis de Mesa.
///
/// Cada quien arrastra su raqueta libremente por su mitad. La pelota rebota contra la raqueta
/// con la velocidad relativa: si empujas hacia adelante sale más fuerte, si barres de lado
/// la arrastras hacia ese lado y le das efecto (la trayectoria se curva).
///
/// Coordenadas de mesa como en Ping Pong: `u` a lo largo (0 = fondo del jugador 0), `v` a lo ancho.
@MainActor
final class TenisMesaEngine {
    enum Fase: Equatable { case saque, juego, punto }

    let players: [Player]
    private(set) var marcador: TenisMesaMarcador
    private(set) var isOver = false

    var onGameOver: ((Int, [Int]) -> Void)?
    /// Dedos actuales, en coordenadas de la vista.
    var touches: [TouchPoint] = []

    // Geometría (puntos)
    private(set) var L: CGFloat = 0
    private(set) var W: CGFloat = 0
    private var horizontal = false

    // Estado
    private(set) var fase: Fase = .saque
    private(set) var ball = CGPoint.zero
    private(set) var vel = CGVector.zero
    /// Efecto: cuánto gira por segundo la dirección de la pelota (radianes).
    private(set) var spin: CGFloat = 0
    private(set) var paddle = [CGPoint.zero, CGPoint.zero]
    private(set) var paddleVel = [CGVector.zero, CGVector.zero]
    private(set) var rallyHits = 0
    private var prevPaddle = [CGPoint.zero, CGPoint.zero]
    private var grabbed: [ObjectIdentifier?] = [nil, nil]
    private var lastTime: Date?
    /// Tiempo de juego (no avanza en pausa).
    private(set) var clock: TimeInterval = 0
    private var faseDesde: TimeInterval = 0
    private var lastHitter: Int?
    private var lastHitAt: TimeInterval = -1
    private var hitGlow: [Double] = [0, 0]
    private var remate: (player: Int, at: TimeInterval)?
    private var ultimoPunto: Int?
    private var botError: [CGFloat] = [0, 0]
    /// El bot ya se alineó y está empujando la pelota del saque.
    private var botSacando = [false, false]
    private var trail: [CGPoint] = []
    /// Chispas de golpes y puntos, en coordenadas de pantalla.
    private let fx = Chispas()

    init(players: [Player], firstServer: Int) {
        self.players = players
        self.marcador = TenisMesaMarcador(primerSaque: firstServer)
    }

    // MARK: Medidas

    var ballRadius: CGFloat { max(7, W * 0.024) }
    /// Radio de la cabeza redonda de la raqueta.
    var paddleRadius: CGFloat { W * 0.1 }
    var halfLength: CGFloat { paddleRadius }
    var halfThickness: CGFloat { paddleRadius }
    var baseSpeed: CGFloat { L * 0.62 }
    var maxSpeed: CGFloat { L * 2.3 }
    /// Aun con la raqueta quieta, la pelota vuelve con al menos esta velocidad hacia el rival.
    var minReturn: CGFloat { L * 0.42 }

    /// Hacia dónde está el rival de `i` en `u`.
    private func forward(_ i: Int) -> CGFloat { i == 0 ? 1 : -1 }
    /// Distancia "desde mi fondo" a `u` real (y al revés).
    private func own(_ i: Int, _ u: CGFloat) -> CGFloat { i == 0 ? u : L - u }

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
            paddle = [CGPoint(x: own(0, L * 0.1), y: W / 2), CGPoint(x: own(1, L * 0.1), y: W / 2)]
            prevPaddle = paddle
            prepararSaque()
        }
        let dt = CGFloat(min(max(now.timeIntervalSince(lastTime ?? now), 0), 1.0 / 30.0))
        lastTime = now
        fx.avanza(Double(dt))
        guard !isOver, dt > 0 else { return }
        clock += Double(dt)
        hitGlow = hitGlow.map { max(0, $0 - Double(dt) * 3) }

        movePaddles(dt)
        switch fase {
        case .punto:
            if clock - faseDesde > 1.1 { prepararSaque() }
            return
        case .saque:
            // Si nadie saca, la pelota sale sola.
            if clock - faseDesde > 6 { saqueAutomatico() }
        case .juego:
            break
        }
        simulate(dt)
    }

    private func simulate(_ dt: CGFloat) {
        if fase == .juego {
            // Efecto Magnus: la dirección gira y el efecto se apaga poco a poco.
            if spin != 0 { vel = tmRotate(vel, by: spin * dt) }
            spin *= exp(-1.1 * dt)
            // Los remates se frenan un poco con el aire.
            if hypot(vel.dx, vel.dy) > baseSpeed * 1.2 {
                let f = exp(-0.3 * dt)
                vel = CGVector(dx: vel.dx * f, dy: vel.dy * f)
            }
            // Pelota casi quieta: rueda hacia el fondo del lado donde está, para que su dueño la alcance.
            if abs(vel.dx) < L * 0.15 {
                vel.dx += (ball.x < L / 2 ? -1 : 1) * L * 0.35 * dt
            }
        }

        let r = ballRadius
        // Subpasos de media pelota: ni la pelota ni una raqueta rápida se atraviesan.
        var travel = hypot(vel.dx, vel.dy) * dt
        for i in 0..<2 {
            travel = max(travel, hypot(paddle[i].x - prevPaddle[i].x, paddle[i].y - prevPaddle[i].y))
        }
        let n = max(1, min(48, Int((travel / (r * 0.5)).rounded(.up))))
        let h = dt / CGFloat(n)
        for s in 1...n {
            let f = CGFloat(s) / CGFloat(n)
            ball.x += vel.dx * h
            ball.y += vel.dy * h
            if ball.y < r {
                ball.y = r
                if vel.dy < 0 { vel.dy = -vel.dy * 0.9; spin *= -0.5; wallHit() }
            }
            if ball.y > W - r {
                ball.y = W - r
                if vel.dy > 0 { vel.dy = -vel.dy * 0.9; spin *= -0.5; wallHit() }
            }
            for i in 0..<2 {
                let p = CGPoint(
                    x: prevPaddle[i].x + (paddle[i].x - prevPaddle[i].x) * f,
                    y: prevPaddle[i].y + (paddle[i].y - prevPaddle[i].y) * f
                )
                collide(i, at: p)
            }
        }
        if fase == .juego {
            trail.append(ball)
            if trail.count > 12 { trail.removeFirst() }
            if ball.x < -r * 2 { punto(para: 1) }
            else if ball.x > L + r * 2 { punto(para: 0) }
        }
    }

    private func wallHit() {
        guard hypot(vel.dx, vel.dy) > L * 0.2 else { return }
        Sonido.play(.pared)
        fx.estallido(en: toScreen(ball), color: Arcade.cyan, cantidad: 5, velocidad: 90)
    }

    private func updateGeometry(_ size: CGSize) {
        let newHorizontal = size.width > size.height
        let newL = max(size.width, size.height)
        let newW = min(size.width, size.height)
        guard newL != L || newW != W || newHorizontal != horizontal else { return }
        if L > 0, W > 0 {
            // Reescalar al doblar o girar el teléfono.
            let su = newL / L, sv = newW / W
            ball = CGPoint(x: ball.x * su, y: ball.y * sv)
            vel = CGVector(dx: vel.dx * su, dy: vel.dy * sv)
            paddle = paddle.map { CGPoint(x: $0.x * su, y: $0.y * sv) }
            prevPaddle = paddle
            trail.removeAll()
        }
        L = newL; W = newW; horizontal = newHorizontal
    }

    private func prepararSaque() {
        fase = .saque
        faseDesde = clock
        let s = marcador.saca
        ball = CGPoint(x: own(s, L * 0.25), y: W / 2)
        vel = .zero
        spin = 0
        trail.removeAll()
        rallyHits = 0
        lastHitter = nil
        botSacando = [false, false]
        refreshBotErrors()
    }

    private func saqueAutomatico() {
        let s = marcador.saca
        let a = CGFloat.random(in: -0.3...0.3)
        vel = CGVector(dx: forward(s) * cos(a) * baseSpeed * 0.8, dy: sin(a) * baseSpeed * 0.8)
        fase = .juego
        faseDesde = clock
        lastHitter = s
        lastHitAt = clock
        Sonido.play(.rebote)
    }

    // MARK: Choque pelota–raqueta

    private func collide(_ i: Int, at P: CGPoint) {
        if fase == .punto { return }
        if fase == .saque && i != marcador.saca { return }
        let r = ballRadius, R = paddleRadius
        // La cabeza es redonda: rebota según dónde le pegue, como una raqueta vista desde arriba.
        let rel = CGVector(dx: ball.x - P.x, dy: ball.y - P.y)
        let dist = hypot(rel.dx, rel.dy)
        guard dist < r + R else { return }
        let n = dist > 0.0001 ? CGVector(dx: rel.dx / dist, dy: rel.dy / dist) : CGVector(dx: forward(i), dy: 0)
        ball = CGPoint(x: P.x + n.dx * (r + R), y: P.y + n.dy * (r + R))

        let pv = paddleVel[i]
        let vr = CGVector(dx: vel.dx - pv.dx, dy: vel.dy - pv.dy)
        let along = tmDot(vr, n)
        guard along < 0 else { return }

        // Rebote con la velocidad relativa: la raqueta es mucho más pesada que la pelota.
        let e: CGFloat = 0.8   // qué tanto rebota
        let mu: CGFloat = 0.32 // qué tanto "agarra" la goma
        let vn = CGVector(dx: n.dx * along, dy: n.dy * along)
        let vt = CGVector(dx: vr.dx - vn.dx, dy: vr.dy - vn.dy)
        var out = CGVector(
            dx: vt.dx * (1 - mu) - vn.dx * e + pv.dx,
            dy: vt.dy * (1 - mu) - vn.dy * e + pv.dy
        )
        let dir = forward(i)
        if n.dx * dir > 0.3 {
            if out.dx * dir < minReturn { out.dx = dir * minReturn }
            // Ni de cara se manda casi de lado: a lo más ~60°, así siempre avanza hacia el rival.
            let maxSide = abs(out.dx) * 1.7
            if abs(out.dy) > maxSide {
                let sp = hypot(out.dx, out.dy)
                let a = atan2(maxSide, abs(out.dx))
                out = CGVector(dx: dir * sp * cos(a), dy: (out.dy > 0 ? 1 : -1) * sp * sin(a))
            }
        }
        var speed = hypot(out.dx, out.dy)
        if speed > maxSpeed {
            out = CGVector(dx: out.dx / speed * maxSpeed, dy: out.dy / speed * maxSpeed)
            speed = maxSpeed
        }
        // Efecto: lo que la goma rozó de lado. La curva se abre hacia el lado contrario del barrido.
        let perp = CGVector(dx: -out.dy / max(speed, 1), dy: out.dx / max(speed, 1))
        spin = tmClamp(spin * 0.3 + tmDot(perp, vt) / L * 0.8, -1.8, 1.8)
        vel = out

        let isNewHit = lastHitter != i || clock - lastHitAt > 0.3
        lastHitter = i
        lastHitAt = clock
        if fase == .saque {
            fase = .juego
            faseDesde = clock
        }
        guard isNewHit else { return }
        rallyHits += 1
        hitGlow[i] = 1
        refreshBotErrors()
        let power = speed / L
        let contact = toScreen(CGPoint(x: ball.x - n.dx * r, y: ball.y - n.dy * r))
        Sonido.play(.rebote, notas: min(12, Int(power * 5) + min(4, rallyHits / 3)))
        fx.estallido(en: contact, color: players[i].color, cantidad: min(26, 6 + Int(power * 9)), velocidad: 120 + power * 120)
        if power > 1.5 {
            remate = (i, clock)
            Haptics.thud()
            Impacto.golpe(.leve, color: players[i].color)
            fx.onda(en: contact, color: players[i].color, radio: 60)
        } else {
            Haptics.hit()
        }
    }

    private func punto(para i: Int) {
        marcador.punto(para: i)
        fase = .punto
        faseDesde = clock
        ultimoPunto = i
        Haptics.thud()
        let goal = toScreen(CGPoint(x: i == 0 ? L : 0, y: tmClamp(ball.y, 0, W)))
        fx.estallido(en: goal, color: players[i].color, cantidad: 44, velocidad: 380, lado: 7, vida: 0.8)
        fx.onda(en: goal, color: players[i].color, radio: 90)
        Impacto.golpe(.fuerte, color: players[i].color)
        Sonido.play(.gol)
        if let g = marcador.ganador {
            isOver = true
            onGameOver?(g, marcador.puntos)
        }
    }

    // MARK: Raquetas

    /// Cada raqueta se queda en su mitad, sin tocar la red.
    private func clampPaddle(_ p: CGPoint, _ i: Int) -> CGPoint {
        let hT = halfThickness
        let gap = ballRadius + hT
        let lo = i == 0 ? 0 : L / 2 + gap
        let hi = i == 0 ? L / 2 - gap : L
        return CGPoint(x: tmClamp(p.x, lo, hi), y: tmClamp(p.y, halfLength * 0.3, W - halfLength * 0.3))
    }

    private func movePaddles(_ dt: CGFloat) {
        var finger: [TouchPoint?] = [nil, nil]
        for t in touches {
            // El dedo es de quien empezó a tocar en su mitad, aunque después cruce la red.
            finger[toField(t.began).x < L / 2 ? 0 : 1] = t
        }
        for i in 0..<2 {
            let old = paddle[i]
            prevPaddle[i] = old
            var next = old
            if let d = players[i].botDifficulty {
                next = tmApproach(old, clampPaddle(botTarget(i, d), i), maxMove: botSpeed(d) * W * dt)
            } else if let t = finger[i] {
                // La raqueta va un poco delante del dedo, para que el dedo no la tape.
                let p = toField(t.location)
                let goal = clampPaddle(CGPoint(x: p.x + forward(i) * W * 0.09, y: p.y), i)
                if grabbed[i] != t.id {
                    // Dedo nuevo: la raqueta aparece ahí sin dar un golpe fantasma.
                    grabbed[i] = t.id
                    next = goal
                    prevPaddle[i] = goal
                } else {
                    next = tmApproach(old, goal, maxMove: W * 10 * dt)
                }
            } else {
                grabbed[i] = nil
            }
            next = clampPaddle(next, i)
            paddle[i] = next
            let v = CGVector(dx: (next.x - prevPaddle[i].x) / dt, dy: (next.y - prevPaddle[i].y) / dt)
            paddleVel[i] = v
        }
    }

    // MARK: Computadora

    private func botSpeed(_ d: BotDifficulty) -> CGFloat {
        switch d {
        case .easy: 1.0
        case .medium: 2.0
        case .hard: 3.6
        }
    }

    private func refreshBotErrors() {
        for i in 0..<2 {
            guard let d = players[i].botDifficulty else { continue }
            let spread: CGFloat = switch d {
            case .easy: 1.7
            case .medium: 0.8
            case .hard: 0.12
            }
            botError[i] = CGFloat.random(in: -spread...spread) * halfLength
        }
    }

    /// Destino de la raqueta del bot, en coordenadas reales.
    private func botTarget(_ i: Int, _ d: BotDifficulty) -> CGPoint {
        let me = CGPoint(x: own(i, paddle[i].x), y: paddle[i].y)
        let bu = own(i, ball.x)
        let away = vel.dx * forward(i) > 0
        let hitU = L * 0.12
        let rest = CGPoint(x: L * 0.1, y: W / 2 + (ball.y - W / 2) * 0.4)
        var t: CGPoint
        switch fase {
        case .punto:
            t = CGPoint(x: L * 0.1, y: W / 2)
        case .saque:
            if marcador.saca != i || clock - faseDesde < 0.6 {
                t = CGPoint(x: L * 0.1, y: marcador.saca == i ? ball.y + botError[i] * 0.3 : W / 2)
            } else {
                let behind = bu - ballRadius - halfThickness - W * 0.06
                if !botSacando[i], me.x <= behind + 2, abs(me.y - ball.y - botError[i] * 0.3) < halfLength * 0.4 {
                    botSacando[i] = true
                }
                if botSacando[i] {
                    // Alineado: empujar a través de la pelota sin detenerse.
                    t = CGPoint(x: bu + W * 0.2, y: ball.y + botSwipe(i, d, from: ball.y))
                } else {
                    t = CGPoint(x: min(me.x, behind), y: ball.y + botError[i] * 0.3)
                }
            }
        case .juego:
            if away || (d == .easy && bu > L * 0.5) {
                t = rest
            } else {
                let (time, v) = predict(i, toU: hitU + L * botLunge(d) * 0.6, useSpin: d != .easy)
                let swing: TimeInterval = d == .hard ? 0.14 : 0.12
                let swipe = botSwipe(i, d, from: v)
                if time < swing {
                    // Golpe: hacia adelante y barriendo hacia donde quiere mandarla;
                    // el barrido cruza la pelota justo a la mitad.
                    t = CGPoint(x: hitU + L * botLunge(d), y: v + botError[i] + swipe)
                } else {
                    t = CGPoint(x: hitU - L * 0.03, y: v + botError[i] - swipe)
                }
            }
        }
        return CGPoint(x: own(i, t.x), y: t.y)
    }

    private func botLunge(_ d: BotDifficulty) -> CGFloat {
        switch d {
        case .easy: 0.03
        case .medium: 0.05
        case .hard: 0.06
        }
    }

    /// Barrido de lado para mandar la pelota lejos de la raqueta rival.
    private func botSwipe(_ i: Int, _ d: BotDifficulty, from v: CGFloat) -> CGFloat {
        guard d != .easy else { return 0 }
        let aim = paddle[1 - i].y > W / 2 ? W * 0.2 : W * 0.8
        let k: CGFloat = d == .hard ? 0.2 : 0.1
        return tmClamp((aim - v) * k, -W * 0.05, W * 0.05)
    }

    /// Cuándo y en qué `v` llega la pelota a la línea de golpe del jugador `i`.
    private func predict(_ i: Int, toU hitU: CGFloat, useSpin: Bool) -> (TimeInterval, CGFloat) {
        var p = ball, v = vel, s = spin
        let r = ballRadius
        let line = hitU + r + halfThickness
        let h: CGFloat = 1.0 / 120
        var time: TimeInterval = 0
        while time < 3 {
            if own(i, p.x) <= line { return (time, p.y) }
            if useSpin, s != 0 { v = tmRotate(v, by: s * h); s *= exp(-1.1 * h) }
            p.x += v.dx * h
            p.y += v.dy * h
            if p.y < r { p.y = r; v.dy = abs(v.dy) * 0.9; s *= -0.5 }
            if p.y > W - r { p.y = W - r; v.dy = -abs(v.dy) * 0.9; s *= -0.5 }
            time += Double(h)
        }
        return (time, p.y)
    }

    // MARK: Dibujo

    private func fieldRect(u0: CGFloat, u1: CGFloat, v0: CGFloat, v1: CGFloat) -> CGRect {
        let a = toScreen(CGPoint(x: u0, y: v0)), b = toScreen(CGPoint(x: u1, y: v1))
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    private func polygon(_ pts: [CGPoint]) -> Path {
        var p = Path()
        p.addLines(pts.map(toScreen))
        p.closeSubpath()
        return p
    }

    /// Mesa, red, raquetas y pelota (va pixelado).
    func draw(_ ctx: GraphicsContext, size: CGSize) {
        guard L > 0 else { return }
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))

        // Mesa azul con orilla blanca y la línea central a lo largo.
        let mesa = fieldRect(u0: 0, u1: L, v0: 0, v1: W)
        ctx.fill(Path(mesa), with: .color(Arcade.darkBlue))
        ctx.stroke(Path(mesa.insetBy(dx: 3, dy: 3)), with: .color(.white), lineWidth: 6)
        ctx.fill(Path(fieldRect(u0: 0, u1: L, v0: W / 2 - 1.5, v1: W / 2 + 1.5)), with: .color(.white.opacity(0.55)))

        // Red de cuadros
        let netT = max(8, L * 0.012)
        ctx.fill(Path(fieldRect(u0: L / 2 - netT / 2, u1: L / 2 + netT / 2, v0: 0, v1: W)), with: .color(Arcade.darkGray))
        let cells = max(1, Int(W / 16))
        for k in 0..<cells where k % 2 == 0 {
            let v0 = CGFloat(k) * W / CGFloat(cells)
            ctx.fill(Path(fieldRect(u0: L / 2 - netT / 2, u1: L / 2 + netT / 2, v0: v0, v1: v0 + W / CGFloat(cells))), with: .color(.white.opacity(0.85)))
        }

        // Raquetas vistas desde arriba: cabeza redonda y mango hacia el fondo de su dueño.
        let R = paddleRadius, borde = max(3, R * 0.12)
        for i in 0..<2 {
            let P = paddle[i]
            let back = -forward(i)
            let color = hitGlow[i] > 0.4 ? Color.white : players[i].color
            let ancho = R * 0.34
            let mango = [
                CGPoint(x: P.x + back * R * 0.6, y: P.y - ancho / 2), CGPoint(x: P.x + back * R * 1.75, y: P.y - ancho / 2),
                CGPoint(x: P.x + back * R * 1.75, y: P.y + ancho / 2), CGPoint(x: P.x + back * R * 0.6, y: P.y + ancho / 2),
            ]
            let mangoBorde = [
                CGPoint(x: P.x + back * R * 0.6, y: P.y - ancho / 2 - borde), CGPoint(x: P.x + back * (R * 1.75 + borde), y: P.y - ancho / 2 - borde),
                CGPoint(x: P.x + back * (R * 1.75 + borde), y: P.y + ancho / 2 + borde), CGPoint(x: P.x + back * R * 0.6, y: P.y + ancho / 2 + borde),
            ]
            ctx.fill(polygon(mangoBorde), with: .color(.black))
            ctx.fill(polygon(mango), with: .color(color))
            let c = toScreen(P)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - R - borde, y: c.y - R - borde, width: (R + borde) * 2, height: (R + borde) * 2)), with: .color(.black))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)), with: .color(color))
            // Línea de la goma, cerca del mango.
            let a = R * 0.55, half = sqrt(max(0, R * R - a * a))
            var linea = Path()
            linea.move(to: toScreen(CGPoint(x: P.x + back * a, y: P.y - half)))
            linea.addLine(to: toScreen(CGPoint(x: P.x + back * a, y: P.y + half)))
            ctx.stroke(linea, with: .color(.black), lineWidth: borde)
        }

        // Pelota con estela (morada si lleva mucho efecto).
        if fase != .punto {
            let r = ballRadius
            let trailColor = abs(spin) > 0.5 ? Arcade.magenta : Arcade.orange
            for (k, p) in trail.enumerated() where k % 2 == 0 {
                let s = toScreen(p)
                let rr = r * CGFloat(0.2 + 0.5 * Double(k + 1) / Double(trail.count + 1))
                ctx.fill(Path(CGRect(x: s.x - rr, y: s.y - rr, width: rr * 2, height: rr * 2)), with: .color(trailColor))
            }
            let b = toScreen(ball)
            let o = max(2, r * 0.3)
            ctx.fill(Path(ellipseIn: CGRect(x: b.x - r - o, y: b.y - r - o, width: (r + o) * 2, height: (r + o) * 2)), with: .color(.black))
            ctx.fill(Path(ellipseIn: CGRect(x: b.x - r, y: b.y - r, width: r * 2, height: r * 2)), with: .color(.white))
        }
        fx.dibuja(ctx)
    }

    /// Marcadores y avisos (van nítidos, en la capa de encima).
    func drawText(_ ctx: GraphicsContext, size: CGSize) {
        guard L > 0 else { return }
        let big = min(W * 0.2, 100)
        for i in 0..<2 {
            var c = ctx
            // A un lado, para no tapar la pelota del saque.
            let right = (i == 0) != horizontal
            let p = toScreen(CGPoint(x: own(i, L * 0.3), y: right ? W * 0.8 : W * 0.2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: textRotation(i))
            c.arcadeText("\(marcador.puntos[i])", size: big, color: players[i].color.opacity(0.4), at: .zero)
            c.arcadeText(players[i].name, size: 15, color: .white.opacity(0.55), at: CGPoint(x: 0, y: big * 0.66))
        }
        guard !isOver else { return }
        switch fase {
        case .saque:
            let s = marcador.saca
            var c = ctx
            let p = toScreen(CGPoint(x: own(s, L * 0.4), y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: textRotation(s))
            let extra = marcador.enVentaja ? (marcador.puntos[0] == marcador.puntos[1] ? "Iguales · " : "Ventaja · ") : ""
            let texto = players[s].isHuman ? "\(extra)Sacas: empuja la pelota" : "\(extra)Saca \(players[s].name)"
            c.arcadeText(texto, size: 15, color: Arcade.yellow, at: .zero)
        case .punto:
            if let w = ultimoPunto {
                var c = ctx
                let p = toScreen(CGPoint(x: own(w, L * 0.4), y: W / 2))
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: textRotation(w))
                c.arcadeText("¡Punto!", size: 26, color: players[w].color, at: .zero)
            }
        case .juego:
            if let r = remate, clock - r.at < 0.7 {
                var c = ctx
                let p = toScreen(CGPoint(x: own(r.player, L * 0.42), y: W / 2))
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: textRotation(r.player))
                c.arcadeText("¡REMATE!", size: 24, color: Arcade.yellow, at: .zero)
            }
        }
    }

    /// Texto orientado hacia cada jugador.
    private func textRotation(_ i: Int) -> Angle {
        if horizontal { return .degrees(i == 0 ? 90 : -90) }
        return .degrees(i == 0 ? 0 : 180)
    }

    // MARK: Solo para pruebas

    /// Pone la pelota en juego en (u, v) con esta velocidad.
    func ponerPelota(_ p: CGPoint, vel v: CGVector, spin s: CGFloat = 0) {
        fase = .juego
        ball = p
        vel = v
        spin = s
        lastHitter = nil
    }
}

// MARK: Vectores

private func tmDot(_ a: CGVector, _ b: CGVector) -> CGFloat { a.dx * b.dx + a.dy * b.dy }

private func tmClamp(_ x: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(hi, max(lo, x)) }

private func tmNormalize(_ v: CGVector) -> CGVector {
    let l = hypot(v.dx, v.dy)
    return l > 0 ? CGVector(dx: v.dx / l, dy: v.dy / l) : v
}

private func tmRotate(_ v: CGVector, by a: CGFloat) -> CGVector {
    let c = cos(a), s = sin(a)
    return CGVector(dx: v.dx * c - v.dy * s, dy: v.dx * s + v.dy * c)
}

private func tmApproach(_ from: CGPoint, _ to: CGPoint, maxMove: CGFloat) -> CGPoint {
    let dx = to.x - from.x, dy = to.y - from.y
    let len = hypot(dx, dy)
    guard len > maxMove, len > 0 else { return to }
    return CGPoint(x: from.x + dx / len * maxMove, y: from.y + dy / len * maxMove)
}
