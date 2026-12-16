import SwiftUI

/// Partículas cuadradas para juegos dibujados en `Canvas`, en las mismas coordenadas del juego.
///
/// ```swift
/// let fx = Chispas()
/// fx.estallido(en: p, color: Arcade.red)      // al romper algo
/// fx.avanza(dt); fx.dibuja(ctx)               // en cada cuadro
/// ```
final class Chispas {
    struct Chispa {
        var pos: CGPoint
        var vel: CGVector
        var edad = 0.0
        var vida: Double
        var lado: CGFloat
        var color: Color
        var gravedad: CGFloat
    }
    struct Onda {
        var centro: CGPoint
        var radio: CGFloat
        var edad = 0.0
        var color: Color
    }

    private(set) var chispas: [Chispa] = []
    private(set) var ondas: [Onda] = []
    private var last: Date?
    /// Tope para que una cadena de explosiones nunca frene el juego.
    static let maximo = 260
    private static let vidaOnda = 0.32

    var isEmpty: Bool { chispas.isEmpty && ondas.isEmpty }

    /// `direccion` (radianes) y `apertura` limitan hacia dónde salen; por omisión, a todos lados.
    func estallido(
        en p: CGPoint, color: Color, cantidad: Int = 14, velocidad: CGFloat = 150, lado: CGFloat = 4,
        vida: Double = 0.5, gravedad: CGFloat = 0, direccion: Double? = nil, apertura: Double = .pi
    ) {
        for _ in 0..<min(cantidad, Self.maximo - chispas.count) {
            let a = direccion.map { $0 + Double.random(in: -apertura / 2...apertura / 2) } ?? Double.random(in: 0..<2 * .pi)
            let v = velocidad * CGFloat.random(in: 0.35...1)
            chispas.append(Chispa(
                pos: p, vel: CGVector(dx: CGFloat(cos(a)) * v, dy: CGFloat(sin(a)) * v),
                vida: vida * Double.random(in: 0.6...1), lado: lado * (Bool.random() ? 1 : 1.5),
                color: Int.random(in: 0..<4) == 0 ? .white : color, gravedad: gravedad
            ))
        }
    }

    /// Cuadro que se abre de golpe desde el centro.
    func onda(en p: CGPoint, color: Color, radio: CGFloat = 40) {
        ondas.append(Onda(centro: p, radio: radio, color: color))
    }

    func limpia() { chispas.removeAll(); ondas.removeAll() }

    func avanza(_ dt: Double) {
        guard dt > 0, !isEmpty else { return }
        let roce = CGFloat(pow(0.1, dt))
        for k in chispas.indices {
            chispas[k].edad += dt
            chispas[k].pos.x += chispas[k].vel.dx * CGFloat(dt)
            chispas[k].pos.y += chispas[k].vel.dy * CGFloat(dt)
            chispas[k].vel.dx *= roce
            chispas[k].vel.dy = chispas[k].vel.dy * roce + chispas[k].gravedad * CGFloat(dt)
        }
        chispas.removeAll { $0.edad >= $0.vida }
        for k in ondas.indices { ondas[k].edad += dt }
        ondas.removeAll { $0.edad >= Self.vidaOnda }
    }

    /// Para motores sin `dt` a mano: usa el reloj del cuadro.
    func avanza(hasta now: Date) {
        defer { last = now }
        if let last { avanza(min(0.05, max(0, now.timeIntervalSince(last)))) }
    }

    func dibuja(_ ctx: GraphicsContext) {
        for o in ondas {
            // Tres tamaños fijos, sin crecer suave.
            let paso = CGFloat(min(2, Int(o.edad / Self.vidaOnda * 3)) + 1) / 3
            let r = o.radio * paso
            ctx.stroke(Path(CGRect(x: o.centro.x - r, y: o.centro.y - r, width: r * 2, height: r * 2)), with: .color(o.color), lineWidth: 4)
        }
        for c in chispas {
            let lado = c.edad > c.vida * 0.65 ? c.lado * 0.6 : c.lado
            ctx.fill(Path(CGRect(x: c.pos.x - lado / 2, y: c.pos.y - lado / 2, width: lado, height: lado)), with: .color(c.color))
        }
    }
}
