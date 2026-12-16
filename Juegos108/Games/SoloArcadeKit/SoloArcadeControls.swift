import SwiftUI

/// Botón redondo que se puede mantener presionado (avisa al bajar y al soltar el dedo).
/// Varios botones funcionan a la vez con dedos distintos.
struct SoloArcadeKey: View {
    let symbol: String
    var caption: String? = nil
    var diameter: CGFloat = 64
    var tint: Color = .white
    var accessibilityName: String
    var onPress: () -> Void
    var onRelease: () -> Void = {}

    @State private var isDown = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: diameter * 0.36, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: diameter, height: diameter)
                .background(
                    Circle().fill(
                        LinearGradient(
                            colors: [tint.opacity(isDown ? 0.8 : 0.45), tint.opacity(isDown ? 0.5 : 0.18)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                )
                .overlay(Circle().strokeBorder(.white.opacity(isDown ? 0.55 : 0.2), lineWidth: 1.5))
                .shadow(color: tint.opacity(isDown ? 0.7 : 0.25), radius: isDown ? 14 : 6)
                .scaleEffect(isDown ? 0.9 : 1)
                .animation(.spring(duration: 0.15), value: isDown)
                .contentShape(Circle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            guard !isDown else { return }
                            isDown = true
                            Haptics.tap()
                            onPress()
                        }
                        .onEnded { _ in
                            guard isDown else { return }
                            isDown = false
                            onRelease()
                        }
                )
            if let caption {
                Text(caption)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityName)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onPress()
            onRelease()
        }
    }
}

/// Cruceta de 4 direcciones.
struct SoloArcadeDPad<Engine: SoloArcadeEngine>: View {
    let engine: Engine
    var size: CGFloat
    var tint: Color = .white
    /// Símbolo del botón de arriba (en Bloques es "caída rápida").
    var upSymbol = "chevron.up"
    var upName = "Arriba"
    var downName = "Abajo"

    var body: some View {
        let keyDiameter = size * 0.36
        let offset = size * 0.33
        ZStack {
            Circle()
                .fill(.white.opacity(0.05))
                .overlay(Circle().strokeBorder(.white.opacity(0.08)))
            key(.up, upSymbol, upName, diameter: keyDiameter).offset(y: -offset)
            key(.down, "chevron.down", downName, diameter: keyDiameter).offset(y: offset)
            key(.left, "chevron.left", "Izquierda", diameter: keyDiameter).offset(x: -offset)
            key(.right, "chevron.right", "Derecha", diameter: keyDiameter).offset(x: offset)
        }
        .frame(width: size, height: size)
    }

    private func key(_ button: SoloArcadeButton, _ symbol: String, _ name: String, diameter: CGFloat) -> some View {
        SoloArcadeKey(
            symbol: symbol,
            diameter: diameter,
            tint: tint,
            accessibilityName: name,
            onPress: { engine.press(button) },
            onRelease: { engine.release(button) }
        )
    }
}

/// Superficie para deslizar el dedo (mueve paleta o nave en relativo, como un trackpad).
struct SoloArcadeTrackpad: View {
    var hint: String
    var tint: Color = .white
    /// Desplazamiento horizontal como fracción del ancho de la superficie.
    var onDrag: (CGFloat) -> Void
    var onTap: () -> Void = {}

    @State private var lastX: CGFloat?
    @State private var travelled: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.05)], startPoint: .top, endPoint: .bottom)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(.white.opacity(0.14), lineWidth: 1)
                )
                .overlay {
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 22, weight: .heavy))
                        Text(hint)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(8)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if let lastX, proxy.size.width > 0 {
                                let dx = value.location.x - lastX
                                travelled += abs(dx)
                                onDrag(dx / proxy.size.width)
                            }
                            lastX = value.location.x
                        }
                        .onEnded { _ in
                            if travelled < 10 { onTap() }
                            lastX = nil
                            travelled = 0
                        }
                )
        }
        .accessibilityElement()
        .accessibilityLabel(hint)
        .accessibilityAddTraits(.allowsDirectInteraction)
    }
}

/// Acomoda dos grupos de controles: lado a lado si sobra ancho, uno sobre otro si no.
struct SoloArcadeControlDeck<Left: View, Right: View>: View {
    let size: CGSize
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right

    var body: some View {
        if size.width >= size.height * 1.25 {
            HStack(spacing: 12) {
                left.frame(maxWidth: .infinity, maxHeight: .infinity)
                right.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: 12) {
                left.frame(maxWidth: .infinity, maxHeight: .infinity)
                right.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

extension CGSize {
    /// Espacio de cada mitad de `SoloArcadeControlDeck` para este tamaño total.
    var soloArcadeDeckHalf: CGSize {
        if width >= height * 1.25 {
            return CGSize(width: Swift.max(0, width / 2 - 6), height: height)
        }
        return CGSize(width: width, height: Swift.max(0, height / 2 - 6))
    }

    /// Tamaño razonable de un control para este espacio.
    func soloArcadeKeySize(fraction: CGFloat = 0.42, min lower: CGFloat = 44, max upper: CGFloat = 84) -> CGFloat {
        Swift.min(Swift.max(Swift.min(width, height) * fraction, lower), upper)
    }
}
