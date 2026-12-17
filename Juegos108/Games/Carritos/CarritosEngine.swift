import SwiftUI

/// Carretera nocturna en pseudo-3D: tu carrito cambia de carril para esquivar el tráfico.
///
/// Coordenadas del mundo: `x` en carriles (centro de la carretera = 0, cada carril mide 1)
/// y `z` = distancia hacia adelante desde la cámara. La pantalla proyecta con perspectiva.
@MainActor
final class CarritosEngine: SoloArcadeEngine {
    nonisolated static let lanes = 4
    nonisolated static let spawnZ: Double = 210
    nonisolated static let playerZ: Double = 3.6
    nonisolated static let trafficSpeed: Double = 24
    nonisolated static let coinPoints = 20
    nonisolated static let nearMissPoints = 25

    struct Car {
        var lane: Int
        var z: Double
        var color: Color
        var truck: Bool
        var passed = false
        var x: Double { CarritosEngine.laneX(lane) }
    }

    struct Coin {
        var lane: Int
        var z: Double
        var x: Double { CarritosEngine.laneX(lane) }
    }

    struct Popup {
        var text: String
        var x: Double
        var born: Double
        var color: Color
    }

    let fieldSize = CGSize(width: 360, height: 600)
    private(set) var score = 0
    private(set) var isOver = false

    private(set) var targetLane = 1
    private(set) var playerX: Double = CarritosEngine.laneX(1)
    private(set) var speed: Double = 46
    private(set) var distance: Double = 0
    private(set) var time: Double = 0
    private(set) var cars: [Car] = []
    private(set) var coins: [Coin] = []
    private(set) var popups: [Popup] = []
    private(set) var coinCount = 0
    private(set) var nearMisses = 0
    private(set) var crashed = false
    private(set) var crashTime: Double = 0
    private(set) var tilt: Double = 0
    private var bonus = 0
    private var lastRowZ: Double = 0
    private var rng: SoloArcadeRandom
    private var touching = false

    let playerColor: Color
    let fx = Chispas()
    /// Monedas y rozones seguidos suben de tono.
    private var streak = 0
    private var streakUntil = 0.0

    static let trafficColors: [Color] = [
        Retro.cyan, Retro.yellow, Retro.magenta, Retro.green, .white, Retro.orange, Retro.blue, Retro.red,
    ]

    init(playerColor: Color, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.playerColor = playerColor
        self.rng = SoloArcadeRandom(seed: seed)
        lastRowZ = 90
    }

    nonisolated static func laneX(_ lane: Int) -> Double { Double(lane) - Double(lanes - 1) / 2 }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Km/h", value: "\(kmh)"),
            SoloArcadeHUDItem(title: "Monedas", value: "\(coinCount)", symbol: "circle.circle.fill"),
        ]
    }

    var kmh: Int { Int(speed * 2.4) }
    var aimsWithTouch: Bool { true }

    // MARK: Controles

    func press(_ button: SoloArcadeButton) {
        switch button {
        case .left: steer(-1)
        case .right: steer(1)
        default: break
        }
    }

    func fieldAim(x: CGFloat, touching now: Bool) {
        if now && !touching { steer(x < 0.5 ? -1 : 1) }
        touching = now
    }

    /// Área grande de la consola: el carrito va hacia el lado que tocas, al instante.
    func padDown(x: CGFloat) { steer(x < 0.5 ? -1 : 1) }

    func steer(_ delta: Int) {
        guard !crashed else { return }
        let next = min(Self.lanes - 1, max(0, targetLane + delta))
        guard next != targetLane else { return }
        targetLane = next
        Haptics.selection()
        Sonido.play(.giro, notas: delta > 0 ? 2 : 0)
    }

    // MARK: Simulación

    func update(dt: Double) {
        guard !isOver else { return }
        time += dt
        if crashed {
            speed = max(0, speed - 160 * dt)
            advance(dt)
            if time - crashTime > 1.1 { isOver = true }
            return
        }

        // Acelera poco a poco hasta ~290 km/h.
        speed = min(122, speed + dt * (speed < 80 ? 0.9 : 0.45))
        let target = Self.laneX(targetLane)
        let step = 9 * dt
        let before = playerX
        playerX += max(-step, min(step, target - playerX))
        tilt += ((playerX - before) / max(dt, 0.001) * 0.06 - tilt) * min(1, dt * 12)

        advance(dt)
        spawnIfNeeded()
        collide()
        popups.removeAll { time - $0.born > 1.1 }
        score = Int(distance * 0.5) + coinCount * Self.coinPoints + bonus
    }

    private func advance(_ dt: Double) {
        distance += speed * dt
        let rel = max(0, speed - Self.trafficSpeed) * dt
        for i in cars.indices { cars[i].z -= rel }
        for i in coins.indices { coins[i].z -= rel }
        lastRowZ -= rel
        cars.removeAll { $0.z < -8 }
        coins.removeAll { $0.z < -4 }
    }

    private func spawnIfNeeded() {
        let relSpeed = max(10, speed - Self.trafficSpeed)
        let gapTime = max(0.62, 1.55 - time * 0.006)
        let gap = gapTime * relSpeed
        guard lastRowZ < Self.spawnZ - gap else { return }

        let maxBlocked = time < 20 ? 1 : (time < 60 ? 2 : 3)
        let blocked = Int.random(in: 1...maxBlocked, using: &rng)
        var lanes = Array(0..<Self.lanes)
        lanes.shuffle(using: &rng)
        let carLanes = Array(lanes.prefix(blocked))
        for lane in carLanes {
            let truck = Int.random(in: 0..<6, using: &rng) == 0
            cars.append(Car(lane: lane, z: Self.spawnZ + Double.random(in: 0...4, using: &rng), color: Self.trafficColors.randomElement(using: &rng)!, truck: truck))
        }
        // Monedas en un carril libre de la misma fila (avanzan junto con ella).
        if Int.random(in: 0..<3, using: &rng) == 0, let free = lanes.dropFirst(blocked).randomElement(using: &rng) {
            coins.append(Coin(lane: free, z: Self.spawnZ + 1))
        }
        lastRowZ = Self.spawnZ
    }

    private func collide() {
        let pz = Self.playerZ
        for i in cars.indices {
            let c = cars[i]
            let length = c.truck ? 5.5 : 4.0
            if abs(c.z - pz) < length && abs(c.x - playerX) < 0.74 {
                crash()
                return
            }
            if !c.passed && c.z < pz - length {
                cars[i].passed = true
                if abs(c.x - playerX) < 1.25 {
                    nearMisses += 1
                    bonus += Self.nearMissPoints
                    popups.append(Popup(text: "¡Rozón! +\(Self.nearMissPoints)", x: playerX, born: time, color: Retro.cyan))
                    Haptics.tap()
                    Sonido.play(.rozon)
                    Impacto.golpe(.leve)
                    fx.estallido(en: CarritosRenderer.playerPoint(self), color: Retro.cyan, cantidad: 12, velocidad: 190)
                }
            }
        }
        var taken: [Int] = []
        for (k, coin) in coins.enumerated() where abs(coin.z - pz) < 2.4 && abs(coin.x - playerX) < 0.6 {
            taken.append(k)
        }
        for k in taken.reversed() {
            coins.remove(at: k)
            coinCount += 1
            popups.append(Popup(text: "+\(Self.coinPoints)", x: playerX, born: time, color: Retro.yellow))
            Haptics.tap()
            streak = time < streakUntil ? streak + 1 : 0
            streakUntil = time + 4
            Sonido.play(.moneda, notas: min(12, streak * 2))
            fx.estallido(en: CarritosRenderer.playerPoint(self), color: Retro.yellow, cantidad: 14, velocidad: 200)
        }
    }

    private func crash() {
        crashed = true
        crashTime = time
        Haptics.thud()
        Haptics.error()
        Sonido.play(.choque)
        Impacto.golpe(.fuerte, color: Retro.red)
        fx.estallido(en: CarritosRenderer.playerPoint(self), color: Retro.orange, cantidad: 40, velocidad: 360, lado: 7, vida: 0.9, gravedad: 300)
    }

    // MARK: Para pruebas

    func placeCar(lane: Int, z: Double) {
        cars.append(Car(lane: lane, z: z, color: .white, truck: false))
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext) {
        CarritosRenderer(engine: self).draw(ctx, size: fieldSize)
    }

    func drawText(_ ctx: GraphicsContext) {
        CarritosRenderer(engine: self).drawText(ctx, size: fieldSize)
    }
}
