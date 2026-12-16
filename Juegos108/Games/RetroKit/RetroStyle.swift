import SwiftUI

/// Paleta y letra "Arcade 80" de los juegos retro (Escuadrón 5, Carritos, Víboras Arena).
///
/// Son los mismos colores puros de la línea Arcade 80 de la app. Están aquí en un solo lugar
/// para que estos juegos sigan el tema compartido con un solo cambio.
enum Retro {
    static let red = Color(hex: 0xFF2E4D)
    static let orange = Color(hex: 0xFF9D00)
    static let yellow = Color(hex: 0xFFE100)
    static let green = Color(hex: 0x00C853)
    static let cyan = Color(hex: 0x22E0FF)
    static let blue = Color(hex: 0x2038FF)
    static let magenta = Color(hex: 0xFF3DD8)
    static let gray = Color(hex: 0x8A8FA8)
    static let darkBlue = Color(hex: 0x0A1470)
    static let darkGreen = Color(hex: 0x005B2A)
    static let darkRed = Color(hex: 0x7A0018)
    static let darkGray = Color(hex: 0x33364A)

    /// Colores eléctricos para víboras, naves y coches.
    static let electric: [Color] = [red, orange, yellow, green, cyan, magenta, Color(hex: 0x7A6BFF), Color(hex: 0xB6F04A), .white]

    /// Letra de los marcadores dentro de los juegos.
    static func font(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .monospaced)
    }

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
