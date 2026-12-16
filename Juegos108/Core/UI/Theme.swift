import SwiftUI

/// Línea de diseño "Arcade 80": pantalla negra, letra de píxeles, marcos rectos de un solo
/// color y nada de degradados, brillos ni esquinas redondas. Guía completa: `docs/ARCADE_80.md`.
enum Theme {
    static let accent = Arcade.yellow
    static let backgroundTop = Color.black
    static let backgroundBottom = Color.black

    static var background: LinearGradient {
        LinearGradient(colors: [.black, .black], startPoint: .top, endPoint: .bottom)
    }

    static let card = Color.black
    static let cardStroke = Arcade.blue
    static let secondaryText = Arcade.cyan

    /// Letra de píxeles para títulos y números. Igual que `Arcade.font`.
    static func titleFont(_ size: CGFloat) -> Font { Arcade.font(size) }
}

extension Color {
    /// `Color(hex: 0xFFC733)`
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Fondo estándar de pantallas de la app.
struct AppBackground: View {
    var body: some View {
        Color.black.ignoresSafeArea()
    }
}

/// Marco recto estándar (los radios de esquina se ignoran: en esta línea todo es cuadrado).
struct CardBackground: ViewModifier {
    var cornerRadius: CGFloat = 20
    func body(content: Content) -> some View {
        content.arcadeFrame(Theme.cardStroke)
    }
}

extension View {
    func cardStyle(cornerRadius: CGFloat = 20) -> some View {
        modifier(CardBackground(cornerRadius: cornerRadius))
    }
}

private extension View {
    /// Toque y vibración al apretar un botón grande.
    func suenaAlTocar(_ isPressed: Bool) -> some View {
        onChange(of: isPressed) { _, pressed in
            guard pressed else { return }
            Haptics.tap()
            Sonido.play(.toque)
        }
    }
}

/// Botón grande principal ("JUGAR", "REVANCHA"): bloque de color con canto naranja que se hunde.
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    var edge: Color = Arcade.orange
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Arcade.font(26))
            .foregroundStyle(.black)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(color)
            .background(alignment: .topLeading) { edge.offset(x: 5, y: 5) }
            .offset(x: configuration.isPressed ? 5 : 0, y: configuration.isPressed ? 5 : 0)
            .padding([.trailing, .bottom], 5)
            .suenaAlTocar(configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var color: Color = Arcade.cyan
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Arcade.font(18))
            .foregroundStyle(configuration.isPressed ? .black : color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(configuration.isPressed ? color : .black)
            .overlay(Rectangle().strokeBorder(color, lineWidth: 3))
            .contentShape(Rectangle())
            .suenaAlTocar(configuration.isPressed)
    }
}
