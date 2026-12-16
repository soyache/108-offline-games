import SwiftUI

// MARK: - Kit compartido de los juegos arcade de un jugador
//
// Bloques, Laberinto, Defensa Estelar, Ladrillos y Serpiente usan este kit:
// - Un motor (`SoloArcadeEngine`) con coordenadas lógicas propias (`fieldSize`),
//   independientes del tamaño de la pantalla. `SoloArcadeScreen` lo escala y centra.
// - `SoloArcadeScreen` reparte cancha, marcador y controles según el pliegue del iPhone Duo.
// - Controles táctiles reutilizables (`SoloArcadeKey`, `SoloArcadeDPad`, `SoloArcadeTrackpad`).

/// Botones virtuales que entienden los motores.
enum SoloArcadeButton: Hashable, CaseIterable {
    case left, right, up, down, action, special
}

/// Un dato del marcador (Nivel 3, Vidas 2…).
struct SoloArcadeHUDItem: Identifiable {
    var id: String { title }
    let title: String
    let value: String
    var symbol: String? = nil
}

/// Contrato de un motor arcade de un jugador.
///
/// El motor se crea en el `init` de la vista raíz del juego (`@State`), así sobrevive
/// a doblar/desdoblar el teléfono.
@MainActor
protocol SoloArcadeEngine: AnyObject {
    /// Tamaño de la cancha en unidades lógicas. La pantalla la escala manteniendo la proporción.
    var fieldSize: CGSize { get }
    var score: Int { get }
    /// `true` cuando la partida terminó (la pantalla reporta el puntaje a la sesión).
    var isOver: Bool { get }
    var hudItems: [SoloArcadeHUDItem] { get }
    /// Si tocar/arrastrar sobre la cancha apunta en X (paleta, nave).
    var aimsWithTouch: Bool { get }

    /// Avanza la simulación `dt` segundos (máximo 1/20 s por llamada).
    func update(dt: Double)
    func press(_ button: SoloArcadeButton)
    func release(_ button: SoloArcadeButton)
    /// Toque corto sobre la cancha.
    func fieldTap()
    /// Deslizar el dedo sobre la cancha (puede llamarse varias veces en un mismo arrastre).
    func fieldSwipe(_ direction: SoloArcadeButton)
    /// Dedo sobre la cancha en X, de 0 (izquierda) a 1 (derecha).
    func fieldAim(x: CGFloat, touching: Bool)
    /// Dibuja en coordenadas lógicas (0…fieldSize).
    func draw(_ ctx: GraphicsContext)
}

extension SoloArcadeEngine {
    var aimsWithTouch: Bool { false }
    func release(_ button: SoloArcadeButton) {}
    func fieldTap() {}
    func fieldSwipe(_ direction: SoloArcadeButton) {}
    func fieldAim(x: CGFloat, touching: Bool) {}
}

/// Generador pseudoaleatorio con semilla (SplitMix64) para que las pruebas sean reproducibles.
struct SoloArcadeRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Encaja un tamaño lógico dentro de un tamaño real, centrado.
enum SoloArcadeFit {
    static func rect(_ field: CGSize, in size: CGSize) -> CGRect {
        guard field.width > 0, field.height > 0, size.width > 0, size.height > 0 else { return .zero }
        let scale = min(size.width / field.width, size.height / field.height)
        let w = field.width * scale, h = field.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }
}

/// Ayudas de dibujo compartidas.
enum SoloArcadeDraw {
    /// Rótulo grande centrado ("¡Nivel 2!", "Pausa"…).
    static func banner(_ ctx: GraphicsContext, at center: CGPoint, title: String, subtitle: String? = nil, size: CGFloat, color: Color = .white) {
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: color.opacity(0.7), radius: size * 0.35))
            layer.draw(
                Text(title)
                    .font(.system(size: size, weight: .heavy, design: .rounded))
                    .foregroundStyle(color),
                at: center
            )
        }
        if let subtitle {
            ctx.draw(
                Text(subtitle)
                    .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8)),
                at: CGPoint(x: center.x, y: center.y + size * 0.95)
            )
        }
    }

    /// Relleno con brillo alrededor.
    static func glow(_ ctx: GraphicsContext, _ path: Path, color: Color, radius: CGFloat, fill: GraphicsContext.Shading? = nil) {
        ctx.drawLayer { layer in
            layer.addFilter(.shadow(color: color, radius: radius))
            layer.fill(path, with: fill ?? .color(color))
        }
    }

    /// Estrella de `points` puntas.
    static func star(center: CGPoint, outer: CGFloat, inner: CGFloat, points: Int = 5, rotation: Double = 0) -> Path {
        var path = Path()
        let count = points * 2
        for k in 0..<count {
            let r = k.isMultiple(of: 2) ? outer : inner
            let a = rotation - .pi / 2 + Double(k) * .pi / Double(points)
            let p = CGPoint(x: center.x + CGFloat(cos(a)) * r, y: center.y + CGFloat(sin(a)) * r)
            if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    /// Fondo de estrellas fijo (se genera con semilla para no parpadear).
    static func starfield(_ ctx: GraphicsContext, size: CGSize, count: Int, seed: UInt64, time: Double, speed: Double = 0) {
        var rng = SoloArcadeRandom(seed: seed)
        for _ in 0..<count {
            let x = CGFloat.random(in: 0...size.width, using: &rng)
            let baseY = Double.random(in: 0...Double(size.height), using: &rng)
            let depth = Double.random(in: 0.3...1, using: &rng)
            let twinkle = 0.55 + 0.45 * sin(time * (1 + depth * 2) + baseY)
            var y = baseY + time * speed * depth
            y = y.truncatingRemainder(dividingBy: Double(size.height))
            let r = CGFloat(0.6 + depth * 1.2)
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - r, y: CGFloat(y) - r, width: r * 2, height: r * 2)),
                with: .color(.white.opacity(0.25 + 0.55 * depth * twinkle))
            )
        }
    }
}
