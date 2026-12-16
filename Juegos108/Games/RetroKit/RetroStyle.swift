import SwiftUI

/// Paleta y letra "Arcade 80" de los juegos retro (Escuadrón 5, Carritos, Víboras Arena).
///
/// Atajos al tema compartido `Arcade` (ver docs/ARCADE_80.md) más un par de ayudas para `Canvas`.
enum Retro {
    static let red = Arcade.red
    static let orange = Arcade.orange
    static let yellow = Arcade.yellow
    static let green = Arcade.green
    static let cyan = Arcade.cyan
    static let blue = Arcade.blue
    static let magenta = Arcade.magenta
    static let gray = Arcade.gray
    static let darkBlue = Arcade.darkBlue
    static let darkGreen = Arcade.darkGreen
    static let darkRed = Arcade.darkRed
    static let darkGray = Arcade.darkGray

    /// Colores eléctricos para víboras, naves y coches.
    static let electric: [Color] = [red, orange, yellow, green, cyan, magenta, Color(hex: 0x7A6BFF), Color(hex: 0xB6F04A), .white]

    /// Letra de los marcadores dentro de los juegos.
    static func font(_ size: CGFloat) -> Font { Arcade.font(size) }

    /// Marco recto de un color, relleno negro (para paneles dibujados en `Canvas`).
    static func panel(_ ctx: GraphicsContext, _ rect: CGRect, border: Color = blue, fill: Color = .black, lineWidth: CGFloat = 2) {
        ctx.fill(Path(rect), with: .color(fill))
        ctx.stroke(Path(rect.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)), with: .color(border), lineWidth: lineWidth)
    }

    /// Cuadrado relleno centrado (partículas, estrellas, chispas).
    static func square(_ c: CGPoint, _ size: CGFloat) -> Path {
        Path(CGRect(x: c.x - size / 2, y: c.y - size / 2, width: size, height: size))
    }
}
