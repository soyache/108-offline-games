import CoreText
import SwiftUI

/// Colores, letra y piezas básicas de la línea "Arcade 80".
enum Arcade {
    // MARK: Paleta (la de las máquinas de 8 bits: pocos colores y puros)
    static let red = Color(hex: 0xFF2E4D)
    static let orange = Color(hex: 0xFF9D00)
    static let yellow = Color(hex: 0xFFE100)
    static let green = Color(hex: 0x00C853)
    static let cyan = Color(hex: 0x22E0FF)
    static let blue = Color(hex: 0x2038FF)
    static let magenta = Color(hex: 0xFF3DD8)
    static let gray = Color(hex: 0x8A8FA8)
    // Variantes oscuras para rellenos grandes (agua, pasto, casillas apagadas).
    static let darkBlue = Color(hex: 0x0A1470)
    static let darkGreen = Color(hex: 0x005B2A)
    static let darkRed = Color(hex: 0x7A0018)
    static let darkGray = Color(hex: 0x33364A)

    // MARK: Letra
    static let fontName = "Arcade108"

    /// Registra la letra una sola vez (funciona también en previews y pruebas).
    static let registerFont: Void = {
        guard let url = Bundle.main.url(forResource: "Arcade108", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    /// Letra de píxeles. El tamaño se ajusta para que cada píxel caiga justo en la pantalla
    /// (a 3x, múltiplos de 10/3 pt). Todo se ve en mayúsculas; tiene acentos, Ñ, ¿ y ¡.
    static func font(_ size: CGFloat) -> Font {
        _ = registerFont
        let step: CGFloat = 10.0 / 3.0
        return .custom(fontName, fixedSize: max(step * 3, (size / step).rounded() * step))
    }

    /// Para párrafos largos (reglas): monoespaciada del sistema, más fácil de leer.
    static let body = Font.system(.subheadline, design: .monospaced).weight(.medium)
}

extension GraphicsContext {
    /// Texto de píxeles dentro de un `Canvas`.
    func arcadeText(_ text: String, size: CGFloat, color: Color = .white, at point: CGPoint, anchor: UnitPoint = .center) {
        draw(Text(text).font(Arcade.font(size)).foregroundStyle(color), at: point, anchor: anchor)
    }
}

extension View {
    /// Marco recto de un color sobre fondo negro.
    func arcadeFrame(_ color: Color = Arcade.blue, lineWidth: CGFloat = 3, fill: Color = .black) -> some View {
        background(fill)
            .overlay(Rectangle().strokeBorder(color, lineWidth: lineWidth).allowsHitTesting(false))
    }

    /// Líneas horizontales de televisor viejo por encima de todo. Ya las ponen la app y `GameHostView`.
    func scanlines() -> some View {
        overlay {
            Image(uiImage: Scanlines.tile)
                .resizable(resizingMode: .tile)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private enum Scanlines {
    static let tile: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 4, height: 3), format: format).image { ctx in
            UIColor.black.withAlphaComponent(0.28).setFill()
            ctx.fill(CGRect(x: 0, y: 2, width: 4, height: 1))
        }
    }()
}

/// Título con sombra de otro color, como los letreros de las máquinas.
struct ArcadeTitle: View {
    let text: String
    var size: CGFloat = 40
    var color: Color = Arcade.yellow
    var shade: Color = Arcade.red

    init(_ text: String, size: CGFloat = 40, color: Color = Arcade.yellow, shade: Color = Arcade.red) {
        self.text = text
        self.size = size
        self.color = color
        self.shade = shade
    }

    var body: some View {
        // ZStack y no sombra: así el encogido por `minimumScaleFactor` afecta igual a las dos capas.
        ZStack(alignment: .topLeading) {
            label.foregroundStyle(shade).offset(x: size * 0.05, y: size * 0.05).accessibilityHidden(true)
            label.foregroundStyle(color)
        }
    }

    private var label: some View {
        Text(text).font(Arcade.font(size)).lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// Ícono + texto para botones y datos (sustituye a `Label`).
struct ArcadeLabel: View {
    let title: String
    let systemImage: String

    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 8) {
            ArcadeSymbol(systemName: systemImage)
            Text(title)
        }
    }
}

/// Barra superior propia: título, volver y botones a la derecha.
/// Con el iPhone Duo plegado los botones pasan a la barra lateral y aquí queda solo el título.
struct ArcadeHeader: View {
    let title: String
    var acciones: [AccionBarra] = []
    var onBack: (() -> Void)?
    @Environment(\.barraLateral) private var barraLateral

    var body: some View {
        HStack(spacing: 14) {
            if let onBack, !barraLateral {
                ArcadeIconButton(symbol: "chevron.left", name: "Volver", action: onBack)
            }
            ArcadeTitle(title, size: 33)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !barraLateral {
                ForEach(Array(acciones.enumerated()), id: \.offset) { _, accion in
                    ArcadeIconButton(symbol: accion.simbolo, name: accion.titulo, color: accion.color, action: accion.accion)
                }
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .barraDuo(onBack.map { [AccionBarra(titulo: "Volver", simbolo: "chevron.left", accion: $0)] } ?? [], lugar: .topBarLeading)
        .barraDuo(acciones)
    }
}

/// Pantalla vacía: muñeco, título, explicación y un botón opcional.
struct ArcadeEmptyState: View {
    let title: String
    let message: String
    var button: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 18) {
            PlayerAvatar(name: "", color: Arcade.cyan, isBot: true, size: 84)
            Text(title).font(Arcade.font(27)).foregroundStyle(Arcade.yellow)
            Text(message).font(Arcade.body).foregroundStyle(.white)
            if let button {
                Button(button, action: action).buttonStyle(PrimaryButtonStyle())
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 340)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Botón cuadrado con un ícono (mínimo 44 pt).
struct ArcadeIconButton: View {
    let symbol: String
    let name: String
    var color: Color = .white
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            Sonido.play(.toque)
            action()
        } label: {
            ArcadeSymbol(systemName: symbol)
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .arcadeFrame(color)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

// MARK: - Aviso

extension View {
    /// Pregunta con dos botones, en lugar de las alertas del sistema.
    func arcadeDialog(
        _ title: String, isPresented: Binding<Bool>, message: String? = nil,
        confirm: String, cancel: String = "Cancelar", muestraAjustes: Bool = false, seGira: Bool = true, giro: Double = 0, action: @escaping () -> Void
    ) -> some View {
        overlay {
            if isPresented.wrappedValue {
                ZStack {
                    Color.black.opacity(0.75).ignoresSafeArea()
                        .onTapGesture {}
                    VStack(spacing: 18) {
                        Text(title)
                            .font(Arcade.font(23))
                            .foregroundStyle(Arcade.yellow)
                        if let message {
                            Text(message)
                                .font(Arcade.body)
                                .foregroundStyle(.white)
                        }
                        Button(cancel) { isPresented.wrappedValue = false }
                            .buttonStyle(PrimaryButtonStyle())
                        Button(confirm) {
                            isPresented.wrappedValue = false
                            action()
                        }
                        .buttonStyle(SecondaryButtonStyle(color: Arcade.red))
                        if muestraAjustes {
                            HStack(spacing: 12) {
                                BotonSonido(conTexto: true)
                                if seGira { BotonGirar() }
                            }
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(22)
                    .frame(maxWidth: 380)
                    .arcadeFrame(Arcade.red, lineWidth: 4)
                    .padding(24)
                    .rotationEffect(.degrees(giro))
                }
                .accessibilityAddTraits(.isModal)
                .zIndex(100)
            }
        }
    }
}
