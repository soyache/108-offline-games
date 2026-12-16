import SwiftUI

// MARK: - Víboras Arena
//
// Arena circular con ~22 víboras controladas por la computadora que se sienten como jugadores
// "en línea": nombres inventados, tabla de posiciones, avisos de quién eliminó a quién y
// jugadores que "entran a la sala" cuando otro muere.
//
// Todo es local y sin red. El motor trabaja en unidades del mundo (la arena mide
// `arenaRadius` de radio, centrada en 0,0); la vista pone la cámara sobre tu cabeza.

/// Colores de una víbora: cuerpo y franjas.
struct ViborasSkin {
    var body: Color
    var stripe: Color
    var glow: Color

    /// Colores eléctricos de la línea Arcade 80: cuerpo y franja.
    static let bots: [ViborasSkin] = [
        ViborasSkin(body: Retro.red, stripe: Retro.yellow, glow: Retro.red),
        ViborasSkin(body: Retro.cyan, stripe: Retro.blue, glow: Retro.cyan),
        ViborasSkin(body: Retro.green, stripe: Retro.darkGreen, glow: Retro.green),
        ViborasSkin(body: Retro.orange, stripe: Retro.darkRed, glow: Retro.orange),
        ViborasSkin(body: Retro.magenta, stripe: Retro.blue, glow: Retro.magenta),
        ViborasSkin(body: Retro.yellow, stripe: .black, glow: Retro.yellow),
        ViborasSkin(body: .white, stripe: Retro.red, glow: .white),
        ViborasSkin(body: Retro.blue, stripe: Retro.cyan, glow: Retro.blue),
        ViborasSkin(body: Retro.magenta, stripe: Retro.yellow, glow: Retro.magenta),
        ViborasSkin(body: Retro.green, stripe: Retro.yellow, glow: Retro.green),
        ViborasSkin(body: Retro.red, stripe: .white, glow: Retro.red),
        ViborasSkin(body: Retro.cyan, stripe: Retro.magenta, glow: Retro.cyan),
        ViborasSkin(body: Retro.darkGray, stripe: Retro.orange, glow: Retro.orange),
        ViborasSkin(body: Retro.orange, stripe: Retro.yellow, glow: Retro.orange),
    ]

    static let foodColors: [Color] = [Retro.red, Retro.yellow, Retro.green, Retro.cyan, Retro.magenta, Retro.orange, .white, Retro.blue]
}

/// Una víbora (tuya o de la computadora).
final class ViborasSnake {
    let id: Int
    var name: String
    let isPlayer: Bool
    var skin: ViborasSkin
    /// Recorrido de la cabeza, del más viejo al más nuevo.
    var trail: [CGPoint]
    var head: CGPoint
    var angle: Double
    var targetAngle: Double
    var mass: Double
    var boosting = false
    var alive = true
    /// Segundos de vida (las recién llegadas son "fantasma" un momento).
    var age: Double = 0
    var kills = 0
    var bestMass: Double

    // IA
    /// 0 = novato, 1 = muy hábil.
    var skill: Double
    var aggression: Double
    var thinkTimer: Double = 0
    var wander: Double
    /// Lugar de la arena al que va viajando, y hasta cuándo.
    var goal: CGPoint?
    var goalUntil: Double = 0
    /// A quién ataca y hasta cuándo; después descansa hasta `huntRest`.
    var huntID: Int?
    var huntUntil: Double = 0
    var huntRest: Double = 0
    /// Lo girado hacia un mismo lado (radianes, se olvida de a poco). Sirve para notar que da vueltas.
    var spin: Double = 0
    /// Hasta cuándo sigue derecho a su destino, sin comida ni ataques, para salir de una vuelta.
    var breakUntil: Double = 0
    var dropTimer: Double = 0

    // Calculado en cada cuadro
    var samples: [CGPoint] = []
    var bounds: CGRect = .null

    init(id: Int, name: String, isPlayer: Bool, skin: ViborasSkin, at p: CGPoint, angle: Double, mass: Double, skill: Double, aggression: Double) {
        self.id = id
        self.name = name
        self.isPlayer = isPlayer
        self.skin = skin
        self.head = p
        self.angle = angle
        self.targetAngle = angle
        self.mass = mass
        self.bestMass = mass
        self.skill = skill
        self.aggression = aggression
        self.wander = 0
        // Cola inicial recta detrás de la cabeza.
        let back = CGPoint(x: -cos(angle), y: -sin(angle))
        let len = Self.bodyLength(mass: mass)
        trail = stride(from: len, through: 0, by: -4).map { d in
            CGPoint(x: p.x + back.x * d, y: p.y + back.y * d)
        }
    }

    static func radius(mass: Double) -> CGFloat { CGFloat(8 + min(17, mass.squareRoot() * 0.75)) }
    static func bodyLength(mass: Double) -> CGFloat { CGFloat(40 + mass * 3.1) }

    /// Radianes por segundo: las grandes giran más despacio.
    var turnRate: Double { 3.4 / (1 + mass / 1100) + 1.2 }
    var radius: CGFloat { Self.radius(mass: mass) }
    var bodyLength: CGFloat { Self.bodyLength(mass: mass) }
    /// Lo que se muestra como "longitud" en la tabla.
    var score: Int { Int(mass * 5) }
    var isGhost: Bool { age < 1.2 }
    var direction: CGVector { CGVector(dx: cos(angle), dy: sin(angle)) }
}

struct ViborasFood {
    var pos: CGPoint
    var value: Double
    var color: Int
    var phase: Double
    var vel: CGVector = .zero
    /// Comida que deja una víbora muerta o al acelerar (no se repone sola).
    var isDrop = false
    var life: Double = .infinity

    var radius: CGFloat { CGFloat(3.2 + min(7, value * 1.6)) }
}

struct ViborasFeedItem: Identifiable {
    let id: Int
    let text: String
    let time: Double
    /// 0 normal, 1 te involucra a ti (resaltado), 2 alguien entró a la sala.
    let kind: Int
}

struct ViborasRankRow: Identifiable {
    let id: Int
    let rank: Int
    let name: String
    let score: Int
    let isPlayer: Bool
    let color: Color
}

@MainActor
final class ViborasEngine {
    static let arenaRadius: CGFloat = 2600
    static let botCount = 22
    static let naturalFood = 1000
    static let normalSpeed: CGFloat = 150
    static let boostSpeed: CGFloat = 300

    enum Phase: Equatable {
        case connecting
        case playing
        case dead
    }

    private(set) var phase: Phase = .connecting
    private(set) var snakes: [ViborasSnake] = []
    private(set) var food: [ViborasFood] = []
    private(set) var feed: [ViborasFeedItem] = []
    private(set) var leaderboard: [ViborasRankRow] = []
    private(set) var playerRank = 0
    private(set) var time: Double = 0
    private(set) var ping = 42
    private(set) var killerName: String?
    private(set) var deathTime: Double = 0
    /// Última posición de tu cabeza (la cámara la sigue aunque mueras).
    private(set) var camera: CGPoint = .zero
    private(set) var cameraZoom: CGFloat = 1
    private(set) var finalScore = 0
    private(set) var finalRank = 0
    let roomNumber: Int
    let server: String

    /// Dirección deseada desde el control (nil = mantener rumbo).
    var steer: Double?
    var boostHeld = false
    /// Chispas en coordenadas de la arena.
    let fx = Chispas()
    /// Bocados seguidos: cada uno suena más agudo.
    private var bites = 0
    private var lastBite = 0.0
    private var lastRank = 0

    private let playerName: String
    private let playerColor: Color
    private var rng: SoloArcadeRandom
    private var nextID = 0
    private var feedID = 0
    private var usedNames: Set<String> = []
    private var pendingJoins: [Double] = []
    private var leaderboardTimer: Double = 0
    private var pingTimer: Double = 0

    init(playerName: String, playerColor: Color, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.playerName = playerName
        self.playerColor = playerColor
        self.rng = SoloArcadeRandom(seed: seed)
        var r = SoloArcadeRandom(seed: seed ^ 0xA5A5)
        roomNumber = Int.random(in: 1000...9999, using: &r)
        server = ["LATAM-2", "LATAM-1", "MX-Norte", "SUR-3", "CARIBE-1"].randomElement(using: &r)!
        for _ in 0..<Self.naturalFood { food.append(randomFood()) }
        for _ in 0..<Self.botCount { spawnBot(announce: false, initial: true) }
        refreshLeaderboard()
    }

    var player: ViborasSnake? { snakes.first(where: \.isPlayer) }
    var aliveCount: Int { snakes.filter(\.alive).count }

    // MARK: Ciclo

    /// Avanza la simulación. `dt` ya viene acotado.
    func update(dt: Double) {
        guard dt > 0 else { return }
        // Pasos cortos para que nadie atraviese a otro.
        var remaining = dt
        while remaining > 0 {
            let step = min(remaining, 1.0 / 60.0)
            tick(step)
            remaining -= step
        }
    }

    /// Entra el jugador a la partida (después de "Conectando…").
    func join() {
        guard phase == .connecting else { return }
        let p = safeSpawnPoint(minDistance: 420)
        // Empieza mirando más o menos hacia el centro, lejos del borde.
        let a = atan2(-Double(p.y), -Double(p.x)) + Double.random(in: -0.8...0.8, using: &rng)
        let s = ViborasSnake(id: takeID(), name: playerName, isPlayer: true, skin: ViborasSkin(body: playerColor, stripe: .black.opacity(0.35), glow: playerColor), at: p, angle: a, mass: 20, skill: 1, aggression: 0)
        snakes.append(s)
        camera = p
        phase = .playing
        push("Te uniste a la sala #\(roomNumber)", kind: 2)
        refreshLeaderboard()
    }

    private func tick(_ dt: Double) {
        time += dt
        fx.avanza(dt)

        // Pensar (IA) y mover.
        for s in snakes where s.alive {
            s.age += dt
            if s.isPlayer {
                if let steer { s.targetAngle = steer }
                s.boosting = boostHeld && s.mass > 12
            } else {
                s.thinkTimer -= dt
                if s.thinkTimer <= 0 {
                    think(s)
                    s.thinkTimer = 0.07 + (1 - s.skill) * 0.25 + Double.random(in: 0...0.05, using: &rng)
                }
            }
            move(s, dt: dt)
        }

        for s in snakes where s.alive { computeSamples(s) }

        eatFood(dt: dt)
        checkCollisions()
        updateFood(dt: dt)

        // Jugadores nuevos que "entran a la sala".
        pendingJoins = pendingJoins.compactMap { t in
            if time >= t { spawnBot(announce: true, initial: false); return nil }
            return t
        }
        snakes.removeAll { !$0.alive && !$0.isPlayer }

        leaderboardTimer -= dt
        if leaderboardTimer <= 0 {
            leaderboardTimer = 0.4
            refreshLeaderboard()
        }
        pingTimer -= dt
        if pingTimer <= 0 {
            pingTimer = Double.random(in: 1.5...3.5, using: &rng)
            ping = max(24, min(95, ping + Int.random(in: -9...9, using: &rng)))
            if Int.random(in: 0..<14, using: &rng) == 0 { ping = Int.random(in: 70...110, using: &rng) }
        }
        feed.removeAll { time - $0.time > 7 }

        // Cámara: sigue tu cabeza y se aleja cuando creces.
        if let p = player, p.alive {
            camera = p.head
            let target = 1 / (1 + CGFloat(p.mass) / 900).squareRoot()
            cameraZoom += (target - cameraZoom) * CGFloat(min(1, dt * 2))
        } else if phase == .connecting {
            // Vista panorámica lenta mientras "conecta".
            let a = time * 0.15
            camera = CGPoint(x: cos(a) * 600, y: sin(a) * 600)
            cameraZoom = 0.8
        }
    }

    private func move(_ s: ViborasSnake, dt: Double) {
        var diff = s.targetAngle - s.angle
        diff = atan2(sin(diff), cos(diff))
        let maxTurn = s.turnRate * dt
        let turn = max(-maxTurn, min(maxTurn, diff))
        s.angle += turn
        s.spin = s.spin * (1 - 0.08 * dt) + turn

        if s.boosting && s.mass <= 12 { s.boosting = false }
        let speed = s.boosting ? Self.boostSpeed : Self.normalSpeed
        s.head.x += CGFloat(cos(s.angle)) * speed * CGFloat(dt)
        s.head.y += CGFloat(sin(s.angle)) * speed * CGFloat(dt)
        if let last = s.trail.last, hypot(s.head.x - last.x, s.head.y - last.y) >= 3 {
            s.trail.append(s.head)
        }

        if s.boosting {
            s.mass -= 6.5 * dt
            s.dropTimer -= dt
            if s.dropTimer <= 0, let tail = s.trail.first {
                s.dropTimer = 0.11
                var f = ViborasFood(pos: tail, value: 0.55, color: Int.random(in: 0..<ViborasSkin.foodColors.count, using: &rng), phase: Double.random(in: 0...6, using: &rng))
                f.isDrop = true
                f.life = 40
                food.append(f)
            }
        }
        s.bestMass = max(s.bestMass, s.mass)

        // Recorta la cola sobrante.
        var total: CGFloat = hypot(s.head.x - (s.trail.last?.x ?? s.head.x), s.head.y - (s.trail.last?.y ?? s.head.y))
        var cut = 0
        var i = s.trail.count - 1
        while i > 0 {
            total += hypot(s.trail[i].x - s.trail[i - 1].x, s.trail[i].y - s.trail[i - 1].y)
            if total > s.bodyLength + 12 { cut = i - 1; break }
            i -= 1
        }
        if cut > 0 { s.trail.removeFirst(cut) }
    }

    /// Puntos del cuerpo a distancia pareja, de la cabeza a la cola.
    private func computeSamples(_ s: ViborasSnake) {
        let r = s.radius
        let spacing = max(3, r * 0.5)
        var out: [CGPoint] = [s.head]
        out.reserveCapacity(Int(s.bodyLength / spacing) + 2)
        var prev = s.head
        var carried: CGFloat = 0
        var travelled: CGFloat = 0
        var minX = s.head.x, maxX = s.head.x, minY = s.head.y, maxY = s.head.y
        var i = s.trail.count - 1
        while i >= 0 && travelled < s.bodyLength {
            let p = s.trail[i]
            let seg = hypot(p.x - prev.x, p.y - prev.y)
            if seg > 0 {
                var d = spacing - carried
                while d <= seg && travelled + d <= s.bodyLength {
                    let t = d / seg
                    let q = CGPoint(x: prev.x + (p.x - prev.x) * t, y: prev.y + (p.y - prev.y) * t)
                    out.append(q)
                    minX = min(minX, q.x); maxX = max(maxX, q.x); minY = min(minY, q.y); maxY = max(maxY, q.y)
                    d += spacing
                }
                carried = seg - (d - spacing)
                travelled += seg
            }
            prev = p
            i -= 1
        }
        s.samples = out
        s.bounds = CGRect(x: minX - r, y: minY - r, width: maxX - minX + 2 * r, height: maxY - minY + 2 * r)
    }

    // MARK: Comida

    private func randomFood() -> ViborasFood {
        let p = randomPointInArena(margin: 60)
        return ViborasFood(
            pos: p,
            value: [0.6, 0.8, 1, 1, 1.4, 2].randomElement(using: &rng)!,
            color: Int.random(in: 0..<ViborasSkin.foodColors.count, using: &rng),
            phase: Double.random(in: 0...6.28, using: &rng)
        )
    }

    private func eatFood(dt: Double) {
        let alive = snakes.filter(\.alive)
        guard !alive.isEmpty else { return }
        var eaten: [Int] = []
        for (k, f) in food.enumerated() {
            for s in alive {
                let r = s.radius
                let reach = r + 34
                let dx = s.head.x - f.pos.x, dy = s.head.y - f.pos.y
                if abs(dx) > reach || abs(dy) > reach { continue }
                let d = hypot(dx, dy)
                if d < r + f.radius * 0.6 {
                    s.mass += f.value
                    eaten.append(k)
                    if s.isPlayer {
                        bites = time - lastBite < 0.7 ? bites + 1 : 0
                        lastBite = time
                        Sonido.play(.comer, notas: min(14, bites), volumen: f.value >= 2 ? 0.8 : 0.45)
                        if f.value >= 2 {
                            Haptics.tap()
                            fx.estallido(en: f.pos, color: ViborasSkin.foodColors[f.color], cantidad: 5, velocidad: 110, vida: 0.35)
                        }
                    }
                    break
                } else if d < reach {
                    // La comida se deja "aspirar" por la cabeza.
                    let pull = CGFloat(min(1, dt * 9))
                    food[k].pos.x += dx * pull * 0.5
                    food[k].pos.y += dy * pull * 0.5
                    break
                }
            }
        }
        for k in eaten.reversed() { food.remove(at: k) }
    }

    private func updateFood(dt: Double) {
        var natural = 0
        var k = 0
        while k < food.count {
            if food[k].isDrop {
                food[k].life -= dt
                if food[k].life <= 0 { food.remove(at: k); continue }
            } else {
                natural += 1
            }
            if food[k].vel != .zero {
                food[k].pos.x += food[k].vel.dx * CGFloat(dt)
                food[k].pos.y += food[k].vel.dy * CGFloat(dt)
                let damp = CGFloat(max(0, 1 - dt * 3.5))
                food[k].vel = CGVector(dx: food[k].vel.dx * damp, dy: food[k].vel.dy * damp)
                if abs(food[k].vel.dx) + abs(food[k].vel.dy) < 2 { food[k].vel = .zero }
            }
            k += 1
        }
        if natural < Self.naturalFood {
            for _ in 0..<min(6, Self.naturalFood - natural) { food.append(randomFood()) }
        }
    }

    // MARK: Choques

    private func checkCollisions() {
        let alive = snakes.filter(\.alive)
        var dying: [(ViborasSnake, ViborasSnake?)] = []
        for a in alive {
            let ra = a.radius
            let h = a.head
            if hypot(h.x, h.y) > Self.arenaRadius - ra {
                dying.append((a, nil))
                continue
            }
            guard !a.isGhost else { continue }
            var killer: ViborasSnake?
            for b in alive where b !== a && !b.isGhost {
                guard b.bounds.insetBy(dx: -ra, dy: -ra).contains(h) else { continue }
                let reach = ra * 0.75 + b.radius * 0.85
                let reach2 = reach * reach
                for p in b.samples {
                    let dx = p.x - h.x, dy = p.y - h.y
                    if dx * dx + dy * dy < reach2 { killer = b; break }
                }
                if killer != nil { break }
            }
            if let killer { dying.append((a, killer)) }
        }
        // Choque de frente entre dos: gana la más grande (la otra se vuelve comida).
        var spared = Set<Int>()
        for (a, killer) in dying {
            guard let b = killer, dying.contains(where: { $0.0 === b && $0.1 === a }) else { continue }
            spared.insert(a.mass >= b.mass ? a.id : b.id)
        }
        for (victim, killer) in dying where victim.alive && !spared.contains(victim.id) {
            kill(victim, by: killer)
        }
    }

    private func kill(_ s: ViborasSnake, by killer: ViborasSnake?) {
        s.alive = false
        // Se convierte en comida brillante.
        let pts = s.samples.isEmpty ? [s.head] : s.samples
        let stride = max(1, pts.count / 90)
        let picked = Swift.stride(from: 0, to: pts.count, by: stride).map { pts[$0] }
        let each = max(0.8, s.mass * 0.75 / Double(max(1, picked.count)))
        for p in picked {
            let jitter = CGVector(dx: CGFloat.random(in: -1...1, using: &rng) * s.radius, dy: CGFloat.random(in: -1...1, using: &rng) * s.radius)
            let push = CGVector(dx: CGFloat.random(in: -60...60, using: &rng), dy: CGFloat.random(in: -60...60, using: &rng))
            var f = ViborasFood(pos: CGPoint(x: p.x + jitter.dx, y: p.y + jitter.dy), value: min(4, each), color: Int.random(in: 0..<ViborasSkin.foodColors.count, using: &rng), phase: Double.random(in: 0...6, using: &rng), vel: push)
            f.isDrop = true
            f.life = 60
            food.append(f)
        }

        // Solo truena lo que pasa cerca de la cámara.
        if hypot(s.head.x - camera.x, s.head.y - camera.y) < 700 {
            fx.estallido(en: s.head, color: s.skin.body, cantidad: 30, velocidad: 300, lado: 7, vida: 0.8)
            fx.onda(en: s.head, color: s.skin.body, radio: 80)
            if !s.isPlayer, killer?.isPlayer != true { Sonido.play(.explosion, volumen: 0.35) }
        }

        if let killer {
            killer.kills += 1
            if s.isPlayer {
                push("\(killer.name) te eliminó", kind: 1)
            } else if killer.isPlayer {
                push("Eliminaste a \(s.name) 🔥", kind: 1)
                Haptics.success()
                Sonido.play(.captura)
                Sonido.play(.poder)
                Impacto.golpe(.medio, color: killer.skin.body)
            } else {
                push("\(killer.name) eliminó a \(s.name)", kind: 0)
            }
        } else {
            push(s.isPlayer ? "Chocaste con el borde" : "\(s.name) chocó con el borde", kind: s.isPlayer ? 1 : 0)
        }

        if s.isPlayer {
            refreshLeaderboard()
            finalRank = playerRank
            finalScore = Int(s.bestMass * 5)
            killerName = killer?.name
            deathTime = time
            phase = .dead
            Haptics.thud()
            Sonido.play(.explosionGrande)
            Sonido.play(.derrota, volumen: 0.8)
            Impacto.golpe(.fuerte, color: Retro.red)
        } else {
            usedNames.remove(s.name)
            pendingJoins.append(time + Double.random(in: 2...7, using: &rng))
        }
    }

    // MARK: Aparecer

    private func takeID() -> Int {
        nextID += 1
        return nextID
    }

    private func randomPointInArena(margin: CGFloat) -> CGPoint {
        let r = (Self.arenaRadius - margin) * CGFloat(Double.random(in: 0...1, using: &rng).squareRoot())
        let a = Double.random(in: 0..<(2 * .pi), using: &rng)
        return CGPoint(x: cos(a) * r, y: sin(a) * r)
    }

    private func safeSpawnPoint(minDistance: CGFloat) -> CGPoint {
        var best = randomPointInArena(margin: 500)
        var bestScore: CGFloat = -1
        for _ in 0..<24 {
            let p = randomPointInArena(margin: 500)
            var nearest = CGFloat.infinity
            for s in snakes where s.alive {
                nearest = min(nearest, hypot(s.head.x - p.x, s.head.y - p.y))
                for (k, q) in s.samples.enumerated() where k % 6 == 0 {
                    nearest = min(nearest, hypot(q.x - p.x, q.y - p.y))
                }
            }
            if nearest >= minDistance { return p }
            if nearest > bestScore { bestScore = nearest; best = p }
        }
        return best
    }

    private func spawnBot(announce: Bool, initial: Bool) {
        let name = freshName()
        // Mezcla de jugadores: muchos normales, algunos novatos y unos pocos muy buenos.
        let roll = Double.random(in: 0...1, using: &rng)
        let skill: Double = roll < 0.25 ? Double.random(in: 0.05...0.3, using: &rng)
            : roll < 0.8 ? Double.random(in: 0.35...0.7, using: &rng)
            : Double.random(in: 0.75...1, using: &rng)
        // Al empezar hay de todo: algunos ya llevan rato jugando y son grandes.
        let mass: Double = initial
            ? [20, 25, 35, 45, 60, 80, 120, 180, 260].randomElement(using: &rng)! * Double.random(in: 0.8...1.3, using: &rng)
            : 20
        let p = safeSpawnPoint(minDistance: 300)
        let s = ViborasSnake(
            id: takeID(), name: name, isPlayer: false,
            skin: ViborasSkin.bots.randomElement(using: &rng)!,
            at: p, angle: Double.random(in: 0..<(2 * .pi), using: &rng), mass: mass,
            skill: skill, aggression: Double.random(in: 0...1, using: &rng) * skill
        )
        if initial { s.age = 5 }
        snakes.append(s)
        computeSamples(s)
        if announce { push("\(name) entró a la sala", kind: 2) }
    }

    private func freshName() -> String {
        let free = ViborasNames.all.filter { !usedNames.contains($0) && $0 != playerName }
        let name = free.randomElement(using: &rng) ?? "Jugador\(Int.random(in: 100...999, using: &rng))"
        usedNames.insert(name)
        return name
    }

    private func push(_ text: String, kind: Int) {
        feedID += 1
        feed.append(ViborasFeedItem(id: feedID, text: text, time: time, kind: kind))
        if feed.count > 5 { feed.removeFirst(feed.count - 5) }
    }

    private func refreshLeaderboard() {
        let ranked = snakes.filter(\.alive).sorted { $0.mass > $1.mass }
        leaderboard = ranked.prefix(10).enumerated().map { i, s in
            ViborasRankRow(id: s.id, rank: i + 1, name: s.name, score: s.score, isPlayer: s.isPlayer, color: s.skin.body)
        }
        if let idx = ranked.firstIndex(where: \.isPlayer) {
            playerRank = idx + 1
            // Llegar al primer lugar se celebra (no al empezar).
            if playerRank == 1, lastRank > 1, phase == .playing { Sonido.play(.nivel) }
            lastRank = playerRank
        }
    }

    // MARK: IA

    private func think(_ s: ViborasSnake) {
        let h = s.head
        let r = s.radius
        let distCenter = hypot(h.x, h.y)
        var desired: Double
        var wantBoost = false

        // Una vuelta y media es una jugada (encerrar a otra); más que eso es quedarse atrapado: se va a otro lado.
        if abs(s.spin) > 3 * .pi { leaveCircle(s) }
        let goal = currentGoal(for: s)

        // 1. Objetivo: borde > salir de una vuelta > ataque > comida > viajar.
        if distCenter > Self.arenaRadius - 260 - r * 3 {
            desired = atan2(-Double(h.y), -Double(h.x)) + Double.random(in: -0.5...0.5, using: &rng)
        } else if time < s.breakUntil {
            desired = atan2(Double(goal.y - h.y), Double(goal.x - h.x))
        } else if let prey = attackTarget(for: s) {
            let lead = CGFloat(60 + r * 4)
            let aim = CGPoint(x: prey.head.x + CGFloat(cos(prey.angle)) * lead, y: prey.head.y + CGFloat(sin(prey.angle)) * lead)
            desired = atan2(Double(aim.y - h.y), Double(aim.x - h.x))
            wantBoost = s.mass > 40 && hypot(aim.x - h.x, aim.y - h.y) < 260
        } else if let target = bestFood(for: s, goal: goal) {
            desired = atan2(Double(target.y - h.y), Double(target.x - h.x))
        } else {
            s.wander = max(-0.6, min(0.6, s.wander + Double.random(in: -0.25...0.25, using: &rng)))
            desired = atan2(Double(goal.y - h.y), Double(goal.x - h.x)) + s.wander
        }

        // 2. Evitar cuerpos: prueba varios rumbos y elige el más libre cerca del deseado.
        let look = 70 + CGFloat(s.skill) * 190 + r * 2.5
        let obstacles = nearbyPoints(around: h, radius: look + 40, excluding: s)
        if !obstacles.isEmpty && s.skill > 0.08 {
            let offsets: [Double] = [0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2]
            var bestAngle = desired
            var bestScore = -Double.infinity
            var forwardClear = true
            for (k, off) in offsets.enumerated() {
                // Se compara contra el rumbo actual (no puede girar en seco).
                let a = s.angle + off
                let clear = rayClearance(from: h, angle: a, length: look, radius: r, points: obstacles)
                if k == 0 && clear < look { forwardClear = false }
                let toward = cos(atan2(sin(a - desired), cos(a - desired)))
                let score = Double(clear / look) * 2.2 + toward * 0.8
                if score > bestScore { bestScore = score; bestAngle = a }
            }
            if !forwardClear || rayClearance(from: h, angle: desired, length: look, radius: r, points: obstacles) < look {
                desired = bestAngle
                // Los buenos aceleran para escapar de una encerrona.
                if s.skill > 0.7 && !forwardClear && s.mass > 30 && Double.random(in: 0...1, using: &rng) < 0.3 { wantBoost = true }
            }
        }

        // Los novatos se distraen.
        desired += Double.random(in: -0.25...0.25, using: &rng) * (1 - s.skill)
        s.targetAngle = desired
        s.boosting = wantBoost
    }

    /// Cada bot viaja por la arena hacia un destino y lo cambia al llegar o al rato.
    private func currentGoal(for s: ViborasSnake) -> CGPoint {
        if let goal = s.goal, time < s.goalUntil, hypot(goal.x - s.head.x, goal.y - s.head.y) > 160 { return goal }
        return travel(s, heading: s.angle + Double.random(in: -1.3...1.3, using: &rng))
    }

    @discardableResult
    private func travel(_ s: ViborasSnake, heading: Double) -> CGPoint {
        let far = CGFloat.random(in: 700...1500, using: &rng)
        var p = CGPoint(x: s.head.x + CGFloat(cos(heading)) * far, y: s.head.y + CGFloat(sin(heading)) * far)
        // Lejos del borde: lo que se sale se trae hacia adentro.
        let limit = Self.arenaRadius - 500, d = hypot(p.x, p.y)
        if d > limit { p = CGPoint(x: p.x / d * limit * 0.8, y: p.y / d * limit * 0.8) }
        s.goal = p
        s.goalUntil = time + Double.random(in: 8...16, using: &rng)
        return p
    }

    /// Deja de girar: sale hacia el lado contrario de la vuelta y descansa de atacar.
    private func leaveCircle(_ s: ViborasSnake) {
        travel(s, heading: s.angle - (s.spin > 0 ? 1 : -1) * Double.random(in: 0.1...0.9, using: &rng))
        s.spin = 0
        s.breakUntil = time + Double.random(in: 1.2...2.2, using: &rng)
        endHunt(s)
    }

    private func endHunt(_ s: ViborasSnake) {
        s.huntID = nil
        s.huntRest = time + Double.random(in: 4...9, using: &rng)
    }

    /// Ataques cortos: unos segundos tras la misma presa y luego a otra cosa.
    private func attackTarget(for s: ViborasSnake) -> ViborasSnake? {
        guard s.aggression > 0.35, s.mass > 30, time >= s.huntRest else { return nil }
        if let id = s.huntID {
            if time < s.huntUntil, let prey = snakes.first(where: { $0.id == id && $0.alive }),
               hypot(prey.head.x - s.head.x, prey.head.y - s.head.y) < 460 { return prey }
            endHunt(s)
            return nil
        }
        var best: ViborasSnake?
        var bestD: CGFloat = 340
        // Si la otra ya viene por ella, no la persigue: las dos se quedarían girando.
        for o in snakes where o.alive && o !== s && !o.isGhost && o.huntID != s.id {
            let d = hypot(o.head.x - s.head.x, o.head.y - s.head.y)
            // Va por los que son más chicos o parecidos.
            if d < bestD && o.mass < s.mass * 1.3 {
                bestD = d
                best = o
            }
        }
        if let best {
            s.huntID = best.id
            s.huntUntil = time + Double.random(in: 2.5...4.5, using: &rng)
        }
        return best
    }

    private func bestFood(for s: ViborasSnake, goal: CGPoint) -> CGPoint? {
        var best: CGPoint?
        var bestScore: CGFloat = 0
        let range: CGFloat = 320
        let h = s.head
        let cx = CGFloat(cos(s.angle)), cy = CGFloat(sin(s.angle))
        let gd = max(1, hypot(goal.x - h.x, goal.y - h.y))
        let gx = (goal.x - h.x) / gd, gy = (goal.y - h.y) / gd
        // Lo que queda dentro de su círculo de giro no lo alcanza nunca: solo le daría vueltas.
        let turn = Self.normalSpeed / CGFloat(s.turnRate) * 1.4
        for f in food {
            let dx = f.pos.x - h.x, dy = f.pos.y - h.y
            if abs(dx) > range || abs(dy) > range { continue }
            let d = max(20, hypot(dx, dy))
            let forward = dx * cx + dy * cy
            let ahead = forward / d
            // No da media vuelta por un bocado; por los restos de otra víbora, sí.
            if ahead < (f.isDrop ? -0.5 : 0.1) { continue }
            let side = abs(dx * cy - dy * cx)
            if hypot(forward, side - turn) < turn - s.radius * 0.5 { continue }
            let onTheWay = (dx * gx + dy * gy) / d
            let score = CGFloat(f.value) / (d + 40) * (1.4 + ahead + onTheWay * 0.6)
            if score > bestScore { bestScore = score; best = f.pos }
        }
        return best
    }

    private func nearbyPoints(around p: CGPoint, radius: CGFloat, excluding me: ViborasSnake) -> [(CGPoint, CGFloat)] {
        var out: [(CGPoint, CGFloat)] = []
        for o in snakes where o.alive && o !== me && !o.isGhost {
            guard o.bounds.insetBy(dx: -radius, dy: -radius).contains(p) else { continue }
            let rr = radius * radius
            let or = o.radius
            for (k, q) in o.samples.enumerated() where k % 2 == 0 {
                let dx = q.x - p.x, dy = q.y - p.y
                if dx * dx + dy * dy < rr { out.append((q, or)) }
            }
        }
        // El borde también es obstáculo.
        let d = hypot(p.x, p.y)
        if d > Self.arenaRadius - radius - 40, d > 0 {
            for k in -3...3 {
                let a = atan2(Double(p.y), Double(p.x)) + Double(k) * 0.05
                out.append((CGPoint(x: cos(a) * Self.arenaRadius, y: sin(a) * Self.arenaRadius), 20))
            }
        }
        return out
    }

    /// Qué tan lejos se puede avanzar en esa dirección sin tocar nada.
    private func rayClearance(from p: CGPoint, angle: Double, length: CGFloat, radius: CGFloat, points: [(CGPoint, CGFloat)]) -> CGFloat {
        let dx = CGFloat(cos(angle)), dy = CGFloat(sin(angle))
        var clear = length
        for (q, qr) in points {
            let vx = q.x - p.x, vy = q.y - p.y
            let along = vx * dx + vy * dy
            guard along > 0, along < clear else { continue }
            let side = abs(vx * dy - vy * dx)
            if side < radius + qr + 6 { clear = along }
        }
        return clear
    }
}

/// Nombres de "jugadores en línea" (inventados).
enum ViborasNames {
    static let all = [
        "ElPaisa_07", "xX_Nocturno_Xx", "Luna🌙", "TacoLoco", "ProGamerMX", "SoyLaReina", "Kaiser",
        "pepito123", "NoobMaster", "Dulce", "ElCheco", "ZeroCool", "Mapache", "Rayo⚡", "Chiqui",
        "Camila♡", "Tío Rata", "Vaquero", "El Tigre", "DarkSoul", "Pixel", "Bombón", "Comandante",
        "Sombra", "Nachito", "Gordo Lolo", "La Jefa", "Mr. Chancla", "Ximena", "Tlacuache", "Kraken",
        "Panchito99", "LaMorena", "Rex", "GG_EZ", "Abuelo Pro", "Chispa", "Mística", "Juanca",
        "Tamalito", "Valkiria", "Dr. Pepe", "SinNombre", "Ninja_Sur", "Medusa", "Polilla", "Capi",
        "ManguitoVerde", "Shadow_Mx", "Ale ♥", "Torbellino", "Brujita", "ElProfe", "Cobra",
    ]
}
