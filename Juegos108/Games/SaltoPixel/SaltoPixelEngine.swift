import SwiftUI

/// Salto Pixel: un muñeco salta de plataforma en plataforma en vista isométrica.
/// Mantienes presionado para cargar el salto y sueltas para saltar: más tiempo, más lejos.
///
/// Mundo: el piso es el plano (x, z) en unidades; `x` crece hacia arriba a la derecha de la pantalla
/// y `z` hacia arriba a la izquierda. Las plataformas miden `platformHeight` de alto.
@MainActor
final class SaltoPixelEngine: SoloArcadeEngine {
    // MARK: Reglas (las pruebas y el texto de reglas las leen)

    nonisolated static let platformHeight: Double = 1
    /// Unidades por segundo de carga.
    nonisolated static let chargeSpeed: Double = 6
    nonisolated static let maxJump: Double = 9.5
    nonisolated static let jumpDuration: Double = 0.5
    /// Radio del "centro": caer ahí suma combo.
    nonisolated static let perfectRadius: Double = 0.28
    nonisolated static let bonusPoints = 5

    enum Shape: Equatable { case box, cylinder }

    struct Platform: Equatable {
        var x: Double
        var z: Double
        /// Medio lado (caja) o radio (cilindro).
        var half: Double
        var shape: Shape
        var color: Color
        /// Plataforma dorada: +`bonusPoints` al caer en ella.
        var bonus = false

        func contains(x px: Double, z pz: Double) -> Bool {
            let dx = px - x, dz = pz - z
            switch shape {
            case .box: return abs(dx) <= half && abs(dz) <= half
            case .cylinder: return dx * dx + dz * dz <= half * half
            }
        }

        func distanceToCenter(x px: Double, z pz: Double) -> Double { hypot(px - x, pz - z) }
    }

    enum Phase: Equatable {
        case idle
        case charging
        case jumping
        case falling
        case over
    }

    struct Popup {
        var text: String
        var x: Double, z: Double
        var born: Double
        var color: Color
    }

    let fieldSize = CGSize(width: 360, height: 600)
    let fx = Chispas()
    let playerColor: Color

    private(set) var score = 0
    private(set) var isOver = false
    private(set) var phase: Phase = .idle
    private(set) var platforms: [Platform] = []
    /// Índice (en `platforms`) de la plataforma donde está parado.
    private(set) var currentIndex = 0
    private(set) var playerX: Double = 0
    private(set) var playerZ: Double = 0
    /// Altura de los pies sobre el piso.
    private(set) var playerY: Double = SaltoPixelEngine.platformHeight
    private(set) var charge: Double = 0
    private(set) var combo = 0
    private(set) var jumps = 0
    private(set) var time: Double = 0
    private(set) var popups: [Popup] = []
    /// Centro de la cámara en el mundo.
    private(set) var cameraX: Double = 0
    private(set) var cameraZ: Double = 0

    private var rng: SoloArcadeRandom
    private var jumpFrom = (x: 0.0, z: 0.0, y: SaltoPixelEngine.platformHeight)
    private var jumpTo = (x: 0.0, z: 0.0)
    private var jumpT: Double = 0
    private var fallStart: Double = 0
    private var fallFloor: Double = 0
    private var tickAt: Double = 0
    private var touching = false
    private var keyDown = false

    static let palette: [Color] = [Arcade.cyan, Arcade.magenta, Arcade.green, Arcade.orange, Arcade.red, Arcade.blue, .white]

    init(playerColor: Color, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.playerColor = playerColor
        rng = SoloArcadeRandom(seed: seed)
        platforms = [Platform(x: 0, z: 0, half: 1.2, shape: .box, color: Arcade.blue)]
        spawnNext()
        let (cx, cz) = cameraTarget
        cameraX = cx
        cameraZ = cz
    }

    var current: Platform { platforms[currentIndex] }
    var next: Platform? { currentIndex + 1 < platforms.count ? platforms[currentIndex + 1] : nil }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Saltos", value: "\(jumps)"),
            SoloArcadeHUDItem(title: "Combo", value: combo > 0 ? "x\(combo)" : "-", symbol: "star.fill"),
        ]
    }

    var aimsWithTouch: Bool { true }

    /// Lo que hunde la plataforma y aplasta al muñeco mientras carga (0…1).
    var squash: Double { phase == .charging ? min(1, charge / Self.maxJump) : 0 }

    // MARK: Controles

    func press(_ button: SoloArcadeButton) {
        guard button == .action || button == .up else { return }
        keyDown = true
        beginCharge()
    }

    func release(_ button: SoloArcadeButton) {
        guard button == .action || button == .up else { return }
        keyDown = false
        releaseCharge()
    }

    func fieldAim(x: CGFloat, touching now: Bool) {
        if now && !touching { beginCharge() }
        if !now && touching { releaseCharge() }
        touching = now
    }

    func beginCharge() {
        guard phase == .idle else { return }
        phase = .charging
        charge = 0
        tickAt = time
        Haptics.selection()
        Sonido.play(.seleccion, notas: 0, volumen: 0.6)
    }

    func releaseCharge() {
        guard phase == .charging else { return }
        jump(distance: charge)
    }

    /// Salta `distance` unidades hacia el centro de la siguiente plataforma.
    func jump(distance: Double) {
        guard phase == .idle || phase == .charging, let next else { return }
        var dx = next.x - playerX, dz = next.z - playerZ
        let len = max(0.0001, hypot(dx, dz))
        dx /= len
        dz /= len
        let d = min(Self.maxJump, max(0, distance))
        jumpFrom = (playerX, playerZ, Self.platformHeight)
        jumpTo = (playerX + dx * d, playerZ + dz * d)
        jumpT = 0
        charge = 0
        phase = .jumping
        Haptics.tap()
        Sonido.play(.salto, notas: Int(d / Self.maxJump * 7))
        fx.estallido(en: SaltoPixelRenderer.screen(self, x: playerX, z: playerZ, y: Self.platformHeight), color: current.color,
                     cantidad: 8, velocidad: 110, lado: 4, vida: 0.35, gravedad: 260, direccion: -.pi / 2, apertura: .pi)
    }

    // MARK: Simulación

    func update(dt: Double) {
        guard !isOver else { return }
        time += dt
        switch phase {
        case .idle, .over:
            break
        case .charging:
            charge = min(Self.maxJump, charge + Self.chargeSpeed * dt)
            // Pitidos que suben de tono mientras carga.
            if time - tickAt >= 0.11 {
                tickAt = time
                Sonido.play(.seleccion, notas: Int(charge / Self.maxJump * 18), volumen: 0.45)
                if charge >= Self.maxJump { Haptics.tap() }
            }
        case .jumping:
            jumpT += dt / Self.jumpDuration
            let t = min(1, jumpT)
            playerX = jumpFrom.x + (jumpTo.x - jumpFrom.x) * t
            playerZ = jumpFrom.z + (jumpTo.z - jumpFrom.z) * t
            let arc = 1.6 + hypot(jumpTo.x - jumpFrom.x, jumpTo.z - jumpFrom.z) * 0.18
            playerY = Self.platformHeight + 4 * arc * t * (1 - t)
            if t >= 1 { land() }
        case .falling:
            playerY = max(fallFloor, playerY - (2 + (time - fallStart) * 18) * dt)
            if time - fallStart > 1.0 {
                phase = .over
                isOver = true
            }
        }
        // La cámara sigue el punto medio entre la plataforma actual y la siguiente.
        let (tx, tz) = cameraTarget
        let k = min(1, dt * 5)
        cameraX += (tx - cameraX) * k
        cameraZ += (tz - cameraZ) * k
        popups.removeAll { time - $0.born > 1.1 }
    }

    private var cameraTarget: (Double, Double) {
        guard let next else { return (current.x, current.z) }
        return ((current.x + next.x) / 2, (current.z + next.z) / 2)
    }

    private func land() {
        playerY = Self.platformHeight
        if let next, next.contains(x: playerX, z: playerZ) {
            succeed(on: next)
        } else if current.contains(x: playerX, z: playerZ) {
            // Se quedó corto pero sigue sobre su plataforma: no pasa nada.
            phase = .idle
            Haptics.tap()
            Sonido.play(.ficha)
        } else {
            fall()
        }
    }

    private func succeed(on platform: Platform) {
        currentIndex += 1
        jumps += 1
        phase = .idle
        let perfect = platform.distanceToCenter(x: playerX, z: playerZ) <= Self.perfectRadius
        var gained = 1
        let where_ = SaltoPixelRenderer.screen(self, x: playerX, z: playerZ, y: Self.platformHeight)
        if perfect {
            combo += 1
            gained = 2 * combo
            Haptics.hit()
            Sonido.play(.moneda, notas: min(12, (combo - 1) * 2))
            Impacto.golpe(.leve, color: Arcade.yellow)
            fx.onda(en: where_, color: Arcade.yellow, radio: 46)
            fx.estallido(en: where_, color: Arcade.yellow, cantidad: 16, velocidad: 200, vida: 0.5)
            popups.append(Popup(text: combo > 1 ? "¡CENTRO x\(combo)! +\(gained)" : "¡CENTRO! +\(gained)", x: playerX, z: playerZ, born: time, color: Arcade.yellow))
        } else {
            combo = 0
            Haptics.tap()
            Sonido.play(.ficha, notas: 2)
            fx.estallido(en: where_, color: platform.color, cantidad: 8, velocidad: 120, vida: 0.35)
            popups.append(Popup(text: "+1", x: playerX, z: playerZ, born: time, color: .white))
        }
        if platform.bonus {
            gained += Self.bonusPoints
            Sonido.play(.poder)
            fx.estallido(en: where_, color: Arcade.magenta, cantidad: 20, velocidad: 240, vida: 0.6)
            popups.append(Popup(text: "BONO +\(Self.bonusPoints)", x: playerX, z: playerZ + 0.9, born: time + 0.15, color: Arcade.magenta))
        }
        score += gained
        // Solo se guardan las últimas plataformas para dibujar.
        if currentIndex > 4 {
            platforms.removeFirst()
            currentIndex -= 1
        }
        spawnNext()
    }

    private func fall() {
        phase = .falling
        fallStart = time
        combo = 0
        // Si cayó detrás de una plataforma queda escondido; si no, al piso.
        fallFloor = 0
        Haptics.thud()
        Haptics.error()
        Sonido.play(.caida)
        Impacto.golpe(.medio, color: Arcade.red)
        fx.estallido(en: SaltoPixelRenderer.screen(self, x: playerX, z: playerZ, y: 0), color: playerColor,
                     cantidad: 24, velocidad: 220, lado: 5, vida: 0.7, gravedad: 300)
    }

    private func spawnNext() {
        let base = platforms[platforms.count - 1]
        let level = Double(jumps)
        let alongX = Bool.random(using: &rng)
        let shape: Shape = Int.random(in: 0..<3, using: &rng) == 0 ? .cylinder : .box
        let maxHalf = max(0.6, 1.3 - level * 0.012)
        let half = Double.random(in: 0.5...maxHalf, using: &rng)
        let maxGap = min(4.2, 1.6 + level * 0.07)
        let gap = Double.random(in: 0.4...maxGap, using: &rng)
        let dist = min(Self.maxJump - 1, base.half + half + gap)
        let bonus = jumps > 0 && Int.random(in: 0..<9, using: &rng) == 0
        var color = Self.palette.randomElement(using: &rng)!
        if color == base.color { color = Self.palette[(Self.palette.firstIndex(of: color)! + 1) % Self.palette.count] }
        platforms.append(Platform(
            x: base.x + (alongX ? dist : 0),
            z: base.z + (alongX ? 0 : dist),
            half: half, shape: shape, color: bonus ? Arcade.yellow : color, bonus: bonus
        ))
    }

    // MARK: Para pruebas

    /// Distancia exacta desde el muñeco hasta el centro de la siguiente plataforma.
    var distanceToNextCenter: Double {
        guard let next else { return 0 }
        return hypot(next.x - playerX, next.z - playerZ)
    }

    func finishJump() {
        while phase == .jumping || phase == .falling { update(dt: 1.0 / 30) }
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext) {
        SaltoPixelRenderer(engine: self).draw(ctx, size: fieldSize)
    }

    func drawText(_ ctx: GraphicsContext) {
        SaltoPixelRenderer(engine: self).drawText(ctx, size: fieldSize)
    }
}
