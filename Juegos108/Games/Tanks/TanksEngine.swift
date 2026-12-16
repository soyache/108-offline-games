import Foundation
import CoreGraphics

/// Mundo de Tanques en unidades fijas (no en puntos de pantalla), con y hacia arriba.
/// La vista lo escala al tamaño que le toque, así que doblar el iPhone Duo no cambia el juego.
struct TanksWorld: Equatable {
    static let width: CGFloat = 1000
    static let height: CGFloat = 620
    static let columns = 200
    static var columnWidth: CGFloat { width / CGFloat(columns) }

    static let gravity: CGFloat = 320
    static let maxHP = 100
    static let tankRadius: CGFloat = 16
    static let blastRadius: CGFloat = 46
    static let directHitDamage = 45

    /// Altura del terreno en cada columna (`columns + 1` puntos).
    var heights: [CGFloat]
    var tankX: [CGFloat]
    var hp: [Int] = [TanksWorld.maxHP, TanksWorld.maxHP]
    /// Viento: aceleración horizontal (unidades/s²). Positivo = hacia la derecha.
    var wind: CGFloat = 0

    init(heights: [CGFloat], tankX: [CGFloat], wind: CGFloat = 0) {
        self.heights = heights
        self.tankX = tankX
        self.wind = wind
    }

    /// Terreno de colinas suaves con valle o montaña al centro.
    static func random(using rng: inout some RandomNumberGenerator) -> TanksWorld {
        var h = [CGFloat](repeating: 0, count: columns + 1)
        let base = CGFloat.random(in: 150...230, using: &rng)
        let waves: [(amp: CGFloat, freq: CGFloat, phase: CGFloat)] = (0..<4).map { k in
            (CGFloat.random(in: 18...60, using: &rng) / CGFloat(k + 1),
             CGFloat(k + 1) * CGFloat.random(in: 0.8...1.6, using: &rng),
             CGFloat.random(in: 0...(2 * .pi), using: &rng))
        }
        let hill = CGFloat.random(in: -60...170, using: &rng)
        for i in 0...columns {
            let x = CGFloat(i) / CGFloat(columns)
            var y = base
            for w in waves { y += w.amp * sin(w.freq * x * 2 * .pi + w.phase) }
            // Montaña (o valle) central para que haya que pensar el tiro.
            let d = (x - 0.5) / 0.16
            y += hill * exp(-d * d)
            h[i] = min(height * 0.72, max(50, y))
        }
        let left = CGFloat.random(in: 0.08...0.2, using: &rng) * width
        let right = CGFloat.random(in: 0.8...0.92, using: &rng) * width
        var world = TanksWorld(heights: h, tankX: [left, right])
        // Plataforma pequeña bajo cada tanque.
        for x in world.tankX { world.flatten(around: x, radius: 22) }
        world.wind = randomWind(using: &rng)
        return world
    }

    static func randomWind(using rng: inout some RandomNumberGenerator) -> CGFloat {
        (CGFloat.random(in: -1...1, using: &rng) * 55).rounded()
    }

    func groundHeight(at x: CGFloat) -> CGFloat {
        let fx = max(0, min(TanksWorld.width, x)) / TanksWorld.columnWidth
        let i = min(TanksWorld.columns - 1, Int(fx))
        let t = fx - CGFloat(i)
        return heights[i] * (1 - t) + heights[i + 1] * t
    }

    /// Centro del tanque (encima del terreno).
    func tankPosition(_ i: Int) -> CGPoint {
        CGPoint(x: tankX[i], y: groundHeight(at: tankX[i]) + TanksWorld.tankRadius * 0.55)
    }

    /// Boca del cañón para un ángulo (grados, 0 = derecha, 90 = arriba).
    func muzzle(_ i: Int, angle: Double) -> CGPoint {
        let p = tankPosition(i)
        let a = angle * .pi / 180
        let len = TanksWorld.tankRadius * 1.6
        return CGPoint(x: p.x + cos(a) * len, y: p.y + TanksWorld.tankRadius * 0.3 + sin(a) * len)
    }

    mutating func flatten(around x: CGFloat, radius: CGFloat) {
        let y = groundHeight(at: x)
        for i in 0...TanksWorld.columns {
            let cx = CGFloat(i) * TanksWorld.columnWidth
            if abs(cx - x) <= radius { heights[i] = y }
        }
    }

    /// Cráter circular en `p`.
    mutating func carve(at p: CGPoint, radius: CGFloat) {
        for i in 0...TanksWorld.columns {
            let cx = CGFloat(i) * TanksWorld.columnWidth
            let dx = cx - p.x
            guard abs(dx) < radius else { continue }
            let dy = sqrt(radius * radius - dx * dx)
            let bottom = p.y - dy
            if heights[i] > bottom {
                // Se quita la parte del círculo que estaba bajo tierra.
                let top = p.y + dy
                let removed = min(heights[i], top) - bottom
                heights[i] = max(20, heights[i] - max(0, removed))
            }
        }
    }
}

/// Un disparo ya calculado: la trayectoria completa y dónde terminó.
struct TanksShot: Equatable {
    enum Impact: Equatable {
        case ground(CGPoint)
        case tank(Int, CGPoint)
        /// Salió por un costado.
        case offscreen
    }

    var points: [CGPoint]
    var impact: Impact
    /// Segundos de vuelo (tiempo de simulación).
    var duration: Double

    var impactPoint: CGPoint? {
        switch impact {
        case .ground(let p), .tank(_, let p): p
        case .offscreen: nil
        }
    }
}

enum TanksPhysics {
    static let dt: CGFloat = 1.0 / 120

    /// Velocidad inicial para una potencia 0…100.
    static func speed(power: Double) -> CGFloat { CGFloat(power) * 7.2 }

    static func simulate(world: TanksWorld, shooter: Int, angle: Double, power: Double) -> TanksShot {
        let a = angle * .pi / 180
        let v0 = speed(power: power)
        var p = world.muzzle(shooter, angle: angle)
        var v = CGVector(dx: cos(a) * v0, dy: sin(a) * v0)
        var points = [p]
        var t: CGFloat = 0
        var k = 0
        while t < 20 {
            v.dx += world.wind * dt
            v.dy -= TanksWorld.gravity * dt
            p.x += v.dx * dt
            p.y += v.dy * dt
            t += dt
            k += 1
            if k % 2 == 0 { points.append(p) }

            for i in 0..<2 {
                // El propio disparo no choca con su tanque al salir.
                if i == shooter && t < 0.15 { continue }
                let c = world.tankPosition(i)
                if hypot(p.x - c.x, p.y - c.y) <= TanksWorld.tankRadius * 1.1 {
                    points.append(p)
                    return TanksShot(points: points, impact: .tank(i, p), duration: Double(t))
                }
            }
            if p.x < -40 || p.x > TanksWorld.width + 40 {
                return TanksShot(points: points, impact: .offscreen, duration: Double(t))
            }
            if p.x >= 0, p.x <= TanksWorld.width, p.y <= world.groundHeight(at: p.x) {
                p.y = world.groundHeight(at: p.x)
                points.append(p)
                return TanksShot(points: points, impact: .ground(p), duration: Double(t))
            }
            if p.y < 0 {
                return TanksShot(points: points, impact: .offscreen, duration: Double(t))
            }
        }
        return TanksShot(points: points, impact: .offscreen, duration: Double(t))
    }

    /// Daño a cada tanque por una explosión.
    static func damage(world: TanksWorld, shot: TanksShot) -> [Int] {
        var result = [0, 0]
        if case .tank(let i, _) = shot.impact { result[i] += TanksWorld.directHitDamage - 25 }
        guard let p = shot.impactPoint else { return result }
        for i in 0..<2 {
            let c = world.tankPosition(i)
            let d = hypot(p.x - c.x, p.y - c.y)
            let reach = TanksWorld.blastRadius + TanksWorld.tankRadius
            if d < reach {
                result[i] += Int((25 * (1 - d / reach)).rounded(.up))
                if d < TanksWorld.tankRadius * 1.2 { result[i] = max(result[i], TanksWorld.directHitDamage) }
            }
        }
        return result
    }

    /// Aplica el disparo: daño, cráter y tanques que caen al nuevo terreno.
    static func apply(_ shot: TanksShot, to world: inout TanksWorld) -> [Int] {
        let dmg = damage(world: world, shot: shot)
        for i in 0..<2 { world.hp[i] = max(0, world.hp[i] - dmg[i]) }
        if let p = shot.impactPoint {
            world.carve(at: p, radius: TanksWorld.blastRadius)
        }
        return dmg
    }
}

/// Puntería de la computadora: busca el mejor tiro simulando y le agrega error según la dificultad.
enum TanksAI {
    struct Aim: Equatable {
        var angle: Double
        var power: Double
    }

    /// Mejor tiro posible (sin error): el que cae más cerca del rival.
    static func bestAim(world: TanksWorld, shooter: Int) -> Aim {
        let target = world.tankPosition(1 - shooter)
        let facingRight = world.tankX[1 - shooter] > world.tankX[shooter]
        func score(_ aim: Aim) -> CGFloat {
            let shot = TanksPhysics.simulate(world: world, shooter: shooter, angle: aim.angle, power: aim.power)
            if case .tank(let i, _) = shot.impact { return i == shooter ? 10_000 : 0 }
            guard let p = shot.impactPoint else { return 5_000 }
            let mine = world.tankPosition(shooter)
            let selfPenalty: CGFloat = hypot(p.x - mine.x, p.y - mine.y) < TanksWorld.blastRadius * 1.5 ? 3_000 : 0
            return hypot(p.x - target.x, p.y - target.y) + selfPenalty
        }
        var best = Aim(angle: facingRight ? 45 : 135, power: 60)
        var bestScore = CGFloat.greatestFiniteMagnitude
        // Búsqueda gruesa…
        for a in stride(from: 15.0, through: 82.0, by: 3.0) {
            for pw in stride(from: 20.0, through: 100.0, by: 3.0) {
                let aim = Aim(angle: facingRight ? a : 180 - a, power: pw)
                let s = score(aim)
                if s < bestScore { bestScore = s; best = aim }
            }
        }
        // …y fina alrededor del mejor.
        let coarse = best
        for da in stride(from: -3.0, through: 3.0, by: 0.5) {
            for dp in stride(from: -3.0, through: 3.0, by: 0.5) {
                let aim = Aim(angle: coarse.angle + da, power: min(100, max(5, coarse.power + dp)))
                let s = score(aim)
                if s < bestScore { bestScore = s; best = aim }
            }
        }
        return best
    }

    static func aim(world: TanksWorld, shooter: Int, difficulty: BotDifficulty, using rng: inout some RandomNumberGenerator) -> Aim {
        var aim = bestAim(world: world, shooter: shooter)
        let (angleError, powerError): (Double, Double) = switch difficulty {
        case .easy: (9, 14)
        case .medium: (3.5, 6)
        case .hard: (0.8, 1.5)
        }
        aim.angle += Double.random(in: -angleError...angleError, using: &rng)
        aim.power = min(100, max(5, aim.power + Double.random(in: -powerError...powerError, using: &rng)))
        return aim
    }
}
