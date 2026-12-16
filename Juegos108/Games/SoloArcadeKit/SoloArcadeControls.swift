import SwiftUI

/// Botón cuadrado que se puede mantener presionado (avisa al bajar y al soltar el dedo).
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
    /// Vuelve solo a `false` también si el sistema cancela el toque (aviso, llamada…).
    @GestureState private var isTouching = false

    var body: some View {
        VStack(spacing: 4) {
            ArcadeSymbol(systemName: symbol)
                .font(.system(size: diameter * 0.36, weight: .heavy))
                .foregroundStyle(isDown ? .black : tint)
                .frame(width: diameter, height: diameter)
                .arcadeFrame(tint, lineWidth: 4, fill: isDown ? tint : .black)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($isTouching) { _, touching, _ in touching = true }
                        .onChanged { _ in
                            guard !isDown else { return }
                            isDown = true
                            Haptics.tap()
                            onPress()
                        }
                        .onEnded { _ in letGo() }
                )
                .onChange(of: isTouching) { _, touching in if !touching { letGo() } }
                .onDisappear(perform: letGo)
            if let caption {
                Text(caption)
                    .font(Arcade.font(diameter >= 72 ? 13 : 10))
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

    private func letGo() {
        guard isDown else { return }
        isDown = false
        onRelease()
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
        let keyDiameter = size * 0.33
        let offset = size * 0.33
        ZStack {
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
            Rectangle()
                .fill(.black)
                .overlay(
                    Rectangle()
                        .strokeBorder(tint, style: StrokeStyle(lineWidth: 3, dash: [9, 6]))
                )
                .overlay {
                    VStack(spacing: 6) {
                        ArcadeSymbol(systemName: "arrow.left.and.right")
                            .font(.system(size: 22, weight: .heavy))
                        Text(hint)
                            .font(Arcade.font(proxy.size.width > 240 ? 17 : 13))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(tint)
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
    func soloArcadeKeySize(fraction: CGFloat = 0.42, min lower: CGFloat = 44, max upper: CGFloat = 104) -> CGFloat {
        Swift.min(Swift.max(Swift.min(width, height) * fraction, lower), upper)
    }
}
