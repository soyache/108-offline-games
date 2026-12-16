import SwiftUI

/// Batalla de 5 naves en una arena espacial sin bordes (lo que sale por un lado entra por el otro).
///
/// Los dos jugadores de la sesión controlan una nave cada uno (o el segundo es un bot) y
/// hay 3 naves más de la computadora. Gana quien quede en pie; si caen los dos jugadores,
/// gana el que aguantó más.
@MainActor
final class EscuadronEngine {
    nonisolated static let shipCount = 5
    nonisolated static let maxHP = 4
    nonisolated static let shipRadius: CGFloat = 17
    nonisolated static let bulletSpeed: CGFloat = 640
    nonisolated static let bulletLife: Double = 1.05
    nonisolated static let countdown: Double = 2.4

    enum Controller: Equatable {
        case human(seat: Int)
        case bot(BotDifficulty)
    }

    struct Ship {
        var name: String
        var color: Color
        var controller: Controller
        /// Índice en `session.players` (0 o 1) o nil para las naves extra.
        var sessionIndex: Int?
        var pos: CGPoint
        var vel: CGVector = .zero
        var angle: Double
        var hp = EscuadronEngine.maxHP
        var alive = true
        var cooldown: Double = 0
        var thrust: CGFloat = 0
        var hitFlash: Double = 0
        var shield: Double = 2.0
        var kills = 0
        var deathTime: Double = 0
        // IA
        var target: Int?
        var thinkTimer: Double = 0
        var noise: Double = 0
        var strafe: Double = 1

        var isBot: Bool { if case .bot = controller { return true } else { return false } }
    }

    struct Bullet {
        var pos: CGPoint
        var vel: CGVector
        var life: Double
        var owner: Int
    }

    struct Particle {
        var pos: CGPoint
        var vel: CGVector
        var life: Double
        var maxLife: Double
        var color: Color
        var size: CGFloat
        /// Onda expansiva en lugar de chispa.
        var ring = false
    }

    struct Message {
        let text: String
        let color: Color
        let time: Double
    }

    /// Lo que manda cada asiento humano.
    struct SeatInput {
        var stick: CGVector = .zero
        var fire = false
    }

    private(set) var ships: [Ship] = []
    private(set) var bullets: [Bullet] = []
    private(set) var particles: [Particle] = []
    private(set) var messages: [Message] = []
    private(set) var time: Double = 0
    private(set) var worldSize = CGSize(width: 700, height: 1000)
    private(set) var winnerShip: Int?
    private(set) var isOver = false
    var inputs: [SeatInput] = [SeatInput(), SeatInput()]
    var onFinish: ((_ winner: Int, _ scores: [Int]) -> Void)?

    private var rng: SoloArcadeRandom
    private var finishAt: Double?
    private var pendingWinner: Int?
    private var lastCount = 99

    static let extraNames = ["Halcón", "Cometa", "Orión"]
    static let extraColors: [Color] = [Retro.yellow, Retro.green, Retro.magenta, Retro.orange, .white, Retro.cyan, Retro.red]

    /// Elige colores para las naves extra que no se parezcan a los de los jugadores.
    static func pickExtraColors(count: Int, avoiding taken: [Color]) -> [Color] {
        func hsb(_ c: Color) -> (h: CGFloat, s: CGFloat) {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(c).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            return (h, s)
        }
        func close(_ a: Color, _ b: Color) -> Bool {
            let x = hsb(a), y = hsb(b)
            if x.s < 0.2 || y.s < 0.2 { return x.s < 0.2 && y.s < 0.2 }
            let d = abs(x.h - y.h)
            return min(d, 1 - d) < 0.07
        }
        var chosen: [Color] = []
        for c in extraColors where chosen.count < count {
            if !(taken + chosen).contains(where: { close($0, c) }) { chosen.append(c) }
        }
        for c in extraColors where chosen.count < count && !chosen.contains(c) { chosen.append(c) }
        return chosen
    }

    init(players: [Player], seed: UInt64 = .random(in: 0...UInt64.max)) {
        rng = SoloArcadeRandom(seed: seed)
        let botLevel = players.compactMap(\.botDifficulty).first ?? .medium
        var list: [Ship] = []
        for (i, p) in players.prefix(2).enumerated() {
            let controller: Controller = p.botDifficulty.map { .bot($0) } ?? .human(seat: i)
            list.append(Ship(name: p.name, color: p.color, controller: controller, sessionIndex: i, pos: .zero, angle: 0))
        }
        let colors = Self.pickExtraColors(count: Self.shipCount - list.count, avoiding: list.map(\.color))
        for k in 0..<(Self.shipCount - list.count) {
            let color = colors[k]
            list.append(Ship(name: Self.extraNames[k % Self.extraNames.count], color: color, controller: .bot(botLevel), sessionIndex: nil, pos: .zero, angle: 0))
        }
        ships = list
        placeShips()
    }

    /// Las naves empiezan en círculo mirando al centro; la del jugador 1 abajo.
    private func placeShips() {
        let c = CGPoint(x: worldSize.width / 2, y: worldSize.height / 2)
        let r = min(worldSize.width, worldSize.height) * 0.36
        for i in ships.indices {
            let a = Double.pi / 2 + Double(i) * 2 * .pi / Double(ships.count)
            ships[i].pos = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
            ships[i].angle = a + .pi
            ships[i].noise = Double.random(in: -1...1, using: &rng)
        }
    }

    /// Ajusta el tamaño del mundo a la proporción de la pantalla (al rotar o doblar).
    func setWorld(_ size: CGSize) {
        guard size.width > 10, size.height > 10 else { return }
        if abs(size.width - worldSize.width) < 1 && abs(size.height - worldSize.height) < 1 { return }
        let sx = size.width / worldSize.width, sy = size.height / worldSize.height
        worldSize = size
        if time < 0.05 {
            placeShips()
        } else {
            for i in ships.indices { ships[i].pos = CGPoint(x: ships[i].pos.x * sx, y: ships[i].pos.y * sy) }
            for i in bullets.indices { bullets[i].pos = CGPoint(x: bullets[i].pos.x * sx, y: bullets[i].pos.y * sy) }
        }
    }

    var isCountingDown: Bool { time < Self.countdown }
    var aliveCount: Int { ships.filter(\.alive).count }

    // MARK: Simulación

    func step(dt: Double) {
        guard dt > 0 else { return }
        time += dt
        updateParticles(dt)
        messages.removeAll { time - $0.time > 2.6 }

        if let finishAt, time >= finishAt, !isOver {
            isOver = true
            onFinish?(pendingWinner ?? 0, sessionScores)
        }
        let count = max(0, Int(ceil(Self.countdown - time)))
        if count != lastCount {
            lastCount = count
            Sonido.play(count == 0 ? .salida : .cuenta)
        }
        guard !isCountingDown else { return }

        for i in ships.indices where ships[i].alive {
            switch ships[i].controller {
            case .human(let seat): controlHuman(i, input: inputs[seat], dt: dt)
            case .bot(let level): controlBot(i, level: level, dt: dt)
            }
            integrate(i, dt: dt)
        }
        separateShips()
        updateBullets(dt)
    }

    private func controlHuman(_ i: Int, input: SeatInput, dt: Double) {
        let mag = min(1, hypot(input.stick.dx, input.stick.dy))
        if mag > 0.2 {
            turn(i, toward: atan2(Double(input.stick.dy), Double(input.stick.dx)), rate: 6.5, dt: dt)
            ships[i].thrust = mag
        } else {
            ships[i].thrust = 0
        }
        if input.fire { fire(i, cooldown: 0.24) }
    }

    private func turn(_ i: Int, toward a: Double, rate: Double, dt: Double) {
        let diff = atan2(sin(a - ships[i].angle), cos(a - ships[i].angle))
        let maxStep = rate * dt
        ships[i].angle += max(-maxStep, min(maxStep, diff))
    }

    private func integrate(_ i: Int, dt: Double) {
        var s = ships[i]
        let accel: CGFloat = 560
        let dir = CGVector(dx: cos(s.angle), dy: sin(s.angle))
        s.vel.dx += dir.dx * accel * s.thrust * CGFloat(dt)
        s.vel.dy += dir.dy * accel * s.thrust * CGFloat(dt)
        let drag = CGFloat(max(0, 1 - 0.9 * dt))
        s.vel.dx *= drag
        s.vel.dy *= drag
        let speed = hypot(s.vel.dx, s.vel.dy)
        let maxSpeed: CGFloat = 330
        if speed > maxSpeed { s.vel.dx *= maxSpeed / speed; s.vel.dy *= maxSpeed / speed }
        s.pos = wrap(CGPoint(x: s.pos.x + s.vel.dx * CGFloat(dt), y: s.pos.y + s.vel.dy * CGFloat(dt)))
        s.cooldown -= dt
        s.hitFlash = max(0, s.hitFlash - dt)
        s.shield = max(0, s.shield - dt)
        ships[i] = s

        // Estela del motor.
        if s.thrust > 0.15 && Int.random(in: 0..<2, using: &rng) == 0 {
            let back = CGPoint(x: s.pos.x - CGFloat(cos(s.angle)) * 16, y: s.pos.y - CGFloat(sin(s.angle)) * 16)
            particles.append(Particle(pos: back, vel: CGVector(dx: -CGFloat(cos(s.angle)) * 80 + CGFloat.random(in: -20...20, using: &rng), dy: -CGFloat(sin(s.angle)) * 80 + CGFloat.random(in: -20...20, using: &rng)), life: 0.35, maxLife: 0.35, color: s.color, size: 3))
        }
    }

    private func fire(_ i: Int, cooldown: Double) {
        guard ships[i].cooldown <= 0, ships[i].alive else { return }
        ships[i].cooldown = cooldown
        let s = ships[i]
        let dir = CGVector(dx: cos(s.angle), dy: sin(s.angle))
        let muzzle = CGPoint(x: s.pos.x + dir.dx * 22, y: s.pos.y + dir.dy * 22)
        bullets.append(Bullet(pos: muzzle, vel: CGVector(dx: dir.dx * Self.bulletSpeed + s.vel.dx * 0.4, dy: dir.dy * Self.bulletSpeed + s.vel.dy * 0.4), life: Self.bulletLife, owner: i))
        if case .human(let seat) = s.controller {
            Haptics.tap()
            Sonido.play(.disparo, notas: seat == 0 ? 0 : 5, volumen: 0.7)
        }
    }

    private func updateBullets(_ dt: Double) {
        var k = 0
        while k < bullets.count {
            bullets[k].life -= dt
            bullets[k].pos = wrap(CGPoint(x: bullets[k].pos.x + bullets[k].vel.dx * CGFloat(dt), y: bullets[k].pos.y + bullets[k].vel.dy * CGFloat(dt)))
            var hit = false
            for i in ships.indices where ships[i].alive && i != bullets[k].owner {
                let d = delta(from: bullets[k].pos, to: ships[i].pos)
                if hypot(d.dx, d.dy) < Self.shipRadius + 3 {
                    damage(i, by: bullets[k].owner)
                    hit = true
                    break
                }
            }
            if hit || bullets[k].life <= 0 { bullets.remove(at: k) } else { k += 1 }
        }
    }

    private func damage(_ i: Int, by attacker: Int) {
        sparks(at: ships[i].pos, color: ships[i].color, count: 8, speed: 140)
        guard ships[i].shield <= 0 else { return }
        ships[i].hp -= 1
        ships[i].hitFlash = 0.14
        if case .human = ships[i].controller {
            Haptics.hit()
            Sonido.play(.impacto)
            Impacto.golpe(.leve)
        } else if case .human = ships[attacker].controller {
            Sonido.play(.impacto, notas: 7, volumen: 0.6)
        }
        if ships[i].hp <= 0 { destroy(i, by: attacker) }
    }

    private func destroy(_ i: Int, by attacker: Int?) {
        ships[i].alive = false
        ships[i].deathTime = time
        sparks(at: ships[i].pos, color: ships[i].color, count: 34, speed: 260)
        sparks(at: ships[i].pos, color: Retro.yellow, count: 18, speed: 180)
        particles.append(Particle(pos: ships[i].pos, vel: .zero, life: 0.6, maxLife: 0.6, color: ships[i].color, size: 70, ring: true))
        Haptics.thud()
        if case .human = ships[i].controller {
            Sonido.play(.explosionGrande)
            Impacto.golpe(.fuerte, color: ships[i].color)
        } else {
            Sonido.play(.explosion)
            Impacto.golpe(.medio)
        }
        if let attacker {
            ships[attacker].kills += 1
            messages.append(Message(text: "\(ships[attacker].name) derribó a \(ships[i].name)", color: ships[attacker].color, time: time))
        }
        checkEnd()
    }

    private func checkEnd() {
        guard pendingWinner == nil else { return }
        let alive = ships.indices.filter { ships[$0].alive }
        let p0 = ships.firstIndex { $0.sessionIndex == 0 }
        let p1 = ships.firstIndex { $0.sessionIndex == 1 }
        let p0Alive = p0.map { ships[$0].alive } ?? false
        let p1Alive = p1.map { ships[$0].alive } ?? false
        let p1IsBot = p1.map { ships[$0].isBot } ?? true

        var winner: Int?
        if alive.count == 1, let last = alive.first, let idx = ships[last].sessionIndex {
            winner = idx
            winnerShip = last
        } else if !p0Alive && (p1IsBot || !p1Alive) {
            // Cayó el jugador 1 contra la computadora, o cayeron los dos humanos.
            if p1IsBot {
                winner = 1
            } else if let p0, let p1 {
                winner = ships[p1].deathTime >= ships[p0].deathTime ? 1 : 0
            }
        } else if !p1Alive && !p1IsBot && !p0Alive {
            winner = 0
        }
        if let winner {
            pendingWinner = winner
            finishAt = time + 1.6
            if winnerShip == nil { winnerShip = ships.firstIndex { $0.sessionIndex == winner } }
        }
    }

    var sessionScores: [Int] {
        [0, 1].map { idx in ships.first { $0.sessionIndex == idx }?.kills ?? 0 }
    }

    // MARK: IA

    private func controlBot(_ i: Int, level: BotDifficulty, dt: Double) {
        let turnRate: Double, cooldown: Double, tolerance: Double, noiseAmp: Double, rethink: Double, lead: Double
        switch level {
        case .easy: (turnRate, cooldown, tolerance, noiseAmp, rethink, lead) = (2.6, 0.75, 0.32, 0.45, 1.3, 0)
        case .medium: (turnRate, cooldown, tolerance, noiseAmp, rethink, lead) = (3.8, 0.46, 0.2, 0.22, 0.8, 0.6)
        case .hard: (turnRate, cooldown, tolerance, noiseAmp, rethink, lead) = (5.2, 0.3, 0.12, 0.07, 0.45, 1)
        }
        ships[i].thinkTimer -= dt
        if ships[i].thinkTimer <= 0 || ships[i].target.map({ !ships[$0].alive }) ?? true {
            ships[i].thinkTimer = rethink * Double.random(in: 0.7...1.3, using: &rng)
            ships[i].target = nearestEnemy(of: i)
            ships[i].noise = Double.random(in: -1...1, using: &rng)
            if Int.random(in: 0..<3, using: &rng) == 0 { ships[i].strafe *= -1 }
        }
        guard let t = ships[i].target else { ships[i].thrust = 0.3; return }

        let me = ships[i]
        let target = ships[t]
        let d = delta(from: me.pos, to: target.pos)
        let dist = hypot(d.dx, d.dy)
        let flight = Double(dist / Self.bulletSpeed) * lead
        let aim = CGVector(dx: d.dx + target.vel.dx * CGFloat(flight), dy: d.dy + target.vel.dy * CGFloat(flight))
        let aimAngle = atan2(Double(aim.dy), Double(aim.dx)) + me.noise * noiseAmp
        var desired = aimAngle
        var thrust: CGFloat = dist > 240 ? 1 : (dist > 130 ? 0.45 : 0)
        if dist < 130 { desired += me.strafe * 0.9 ; thrust = 0.7 }

        // Esquivar balas (medio a veces, difícil siempre).
        if level != .easy, let threat = incomingBullet(for: i), level == .hard || Int.random(in: 0..<3, using: &rng) == 0 {
            desired = atan2(Double(threat.dy), Double(threat.dx)) + .pi / 2 * me.strafe
            thrust = 1
        }

        turn(i, toward: desired, rate: turnRate, dt: dt)
        ships[i].thrust = thrust
        let err = abs(atan2(sin(aimAngle - ships[i].angle), cos(aimAngle - ships[i].angle)))
        if err < tolerance && dist < 470 { fire(i, cooldown: cooldown * Double.random(in: 0.85...1.25, using: &rng)) }
    }

    private func nearestEnemy(of i: Int) -> Int? {
        var best: Int?
        var bestD = CGFloat.infinity
        for j in ships.indices where j != i && ships[j].alive {
            let d = delta(from: ships[i].pos, to: ships[j].pos)
            // Un poco al azar para que no todos persigan al mismo.
            let score = hypot(d.dx, d.dy) * CGFloat.random(in: 0.8...1.2, using: &rng)
            if score < bestD { bestD = score; best = j }
        }
        return best
    }

    /// Velocidad de una bala que viene directo hacia la nave `i`, si la hay.
    private func incomingBullet(for i: Int) -> CGVector? {
        for b in bullets where b.owner != i {
            let d = delta(from: b.pos, to: ships[i].pos)
            let dist = hypot(d.dx, d.dy)
            guard dist < 170 else { continue }
            let speed = hypot(b.vel.dx, b.vel.dy)
            let closing = (d.dx * b.vel.dx + d.dy * b.vel.dy) / max(1, dist * speed)
            if closing > 0.93 { return b.vel }
        }
        return nil
    }

    // MARK: Ayudas

    private func separateShips() {
        for i in ships.indices where ships[i].alive {
            for j in ships.indices where j > i && ships[j].alive {
                let d = delta(from: ships[i].pos, to: ships[j].pos)
                let dist = hypot(d.dx, d.dy)
                let minD = Self.shipRadius * 2
                if dist < minD && dist > 0.01 {
                    let push = (minD - dist) / 2
                    let nx = d.dx / dist, ny = d.dy / dist
                    ships[i].pos = wrap(CGPoint(x: ships[i].pos.x - nx * push, y: ships[i].pos.y - ny * push))
                    ships[j].pos = wrap(CGPoint(x: ships[j].pos.x + nx * push, y: ships[j].pos.y + ny * push))
                    // Rebote suave.
                    let rel = (ships[j].vel.dx - ships[i].vel.dx) * nx + (ships[j].vel.dy - ships[i].vel.dy) * ny
                    if rel < 0 {
                        ships[i].vel.dx += rel * nx; ships[i].vel.dy += rel * ny
                        ships[j].vel.dx -= rel * nx; ships[j].vel.dy -= rel * ny
                    }
                }
            }
        }
    }

    private func sparks(at p: CGPoint, color: Color, count: Int, speed: CGFloat) {
        for _ in 0..<count {
            let a = Double.random(in: 0..<(2 * .pi), using: &rng)
            let v = CGFloat.random(in: speed * 0.3...speed, using: &rng)
            let life = Double.random(in: 0.3...0.8, using: &rng)
            particles.append(Particle(pos: p, vel: CGVector(dx: CGFloat(cos(a)) * v, dy: CGFloat(sin(a)) * v), life: life, maxLife: life, color: color, size: CGFloat.random(in: 1.5...3.5, using: &rng)))
        }
    }

    private func updateParticles(_ dt: Double) {
        var k = 0
        while k < particles.count {
            particles[k].life -= dt
            if particles[k].life <= 0 { particles.remove(at: k); continue }
            particles[k].pos.x += particles[k].vel.dx * CGFloat(dt)
            particles[k].pos.y += particles[k].vel.dy * CGFloat(dt)
            let damp = CGFloat(max(0, 1 - 2.2 * dt))
            particles[k].vel.dx *= damp
            particles[k].vel.dy *= damp
            k += 1
        }
    }

    func wrap(_ p: CGPoint) -> CGPoint {
        var x = p.x.truncatingRemainder(dividingBy: worldSize.width)
        var y = p.y.truncatingRemainder(dividingBy: worldSize.height)
        if x < 0 { x += worldSize.width }
        if y < 0 { y += worldSize.height }
        return CGPoint(x: x, y: y)
    }

    /// Diferencia más corta de `a` a `b` contando que el mundo da la vuelta.
    func delta(from a: CGPoint, to b: CGPoint) -> CGVector {
        var dx = b.x - a.x, dy = b.y - a.y
        if dx > worldSize.width / 2 { dx -= worldSize.width } else if dx < -worldSize.width / 2 { dx += worldSize.width }
        if dy > worldSize.height / 2 { dy -= worldSize.height } else if dy < -worldSize.height / 2 { dy += worldSize.height }
        return CGVector(dx: dx, dy: dy)
    }

    // MARK: Para pruebas

    func forceDestroy(_ i: Int, by attacker: Int?) {
        guard ships[i].alive else { return }
        destroy(i, by: attacker)
    }

    func skipCountdown() { time = max(time, Self.countdown) }
}
