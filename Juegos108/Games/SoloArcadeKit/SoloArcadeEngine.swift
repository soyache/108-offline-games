import SwiftUI

// MARK: - Kit compartido de los juegos arcade de un jugador
//
// Bloques, Laberinto, Defensa Estelar, Ladrillos y Serpiente usan este kit:
// - Un motor (`SoloArcadeEngine`) con coordenadas lógicas propias (`fieldSize`),
//   independientes del tamaño de la pantalla. `SoloArcadeScreen` lo escala y centra.
// - `SoloArcadeScreen` reparte cancha, marcador y controles según el pliegue del iPhone Duo.
// - Se juegan como consola (`Consola.swift`): palanca, botones A/B o área de deslizar, de bolsillo de pie o con mandos acostado.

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
    /// Chispas en coordenadas lógicas. El motor las lanza; la pantalla las mueve y dibuja encima.
    var fx: Chispas { get }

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
    /// Área de deslizar de la consola: desplazamiento como fracción del ancho de la cancha.
    func padDrag(by fraction: CGFloat)
    /// Toque corto en el área de deslizar; `x` de 0 (izquierda) a 1 (derecha).
    func padTap(x: CGFloat)
    /// Dedo recién puesto en el área de deslizar, antes de saber si desliza o toca.
    func padDown(x: CGFloat)
    /// Dibuja en coordenadas lógicas (0…fieldSize).
    /// Va pixelado: aquí solo figuras, nada de texto.
    func draw(_ ctx: GraphicsContext)
    /// Letreros y puntos flotantes, en las mismas coordenadas, nítidos por encima de la cancha.
    func drawText(_ ctx: GraphicsContext)
}

extension SoloArcadeEngine {
    var aimsWithTouch: Bool { false }
    func release(_ button: SoloArcadeButton) {}
    func fieldTap() {}
    func fieldSwipe(_ direction: SoloArcadeButton) {}
    func fieldAim(x: CGFloat, touching: Bool) {}
    func padDrag(by fraction: CGFloat) {}
    func padTap(x: CGFloat) {}
    func padDown(x: CGFloat) {}
    func drawText(_ ctx: GraphicsContext) {}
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
        let text = ctx.resolve(Text(title).font(Arcade.font(size)).foregroundStyle(color))
        let box = text.measure(in: CGSize(width: 2000, height: 200))
        let frame = CGRect(x: center.x - box.width / 2 - 14, y: center.y - box.height / 2 - 10, width: box.width + 28, height: box.height + 20)
        ctx.fill(Path(frame), with: .color(.black))
        ctx.stroke(Path(frame), with: .color(color), lineWidth: 3)
        ctx.draw(text, at: center)
        if let subtitle {
            ctx.arcadeText(subtitle, size: size * 0.45, at: CGPoint(x: center.x, y: frame.maxY + size * 0.6))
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
            let on = (time * (0.5 + depth) + baseY).truncatingRemainder(dividingBy: 3) > 0.4
            guard on else { continue }
            let y = (baseY + time * speed * depth).truncatingRemainder(dividingBy: Double(size.height))
            ctx.fill(
                Path(CGRect(x: x, y: CGFloat(y), width: 3, height: 3)),
                with: .color(depth > 0.75 ? .white : depth > 0.5 ? Arcade.cyan : Arcade.darkGray)
            )
        }
    }
}
