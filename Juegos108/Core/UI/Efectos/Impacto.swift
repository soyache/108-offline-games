import Observation
import SwiftUI

/// Sacudida de pantalla y destello de marco para los golpes fuertes. `GameHostView` los dibuja;
/// los juegos solo avisan: `Impacto.golpe(.fuerte, color: player.color)`.
///
/// Se puede llamar desde el `step` de un motor (dentro de un `Canvas`): el cambio se aplica después.
/// Con "Reducir movimiento" no hay sacudida, solo un marco fijo breve.
@MainActor
@Observable
final class Impacto {
    static let shared = Impacto()

    enum Fuerza { case leve, medio, fuerte
        var puntos: CGFloat { switch self { case .leve: 3; case .medio: 6; case .fuerte: 12 } }
        var pasos: Int { switch self { case .leve: 4; case .medio: 6; case .fuerte: 10 } }
    }

    fileprivate(set) var offset: CGSize = .zero
    /// Color del marco encendido, o `nil` si no hay destello.
    fileprivate(set) var marco: Color?
    @ObservationIgnored private var shake: Task<Void, Never>?
    @ObservationIgnored private var glow: Task<Void, Never>?
    @ObservationIgnored private var current: CGFloat = 0

    static func golpe(_ fuerza: Fuerza, color: Color? = nil) {
        Task { @MainActor in shared.start(fuerza, color: color) }
    }

    private func start(_ fuerza: Fuerza, color: Color?) {
        if !UIAccessibility.isReduceMotionEnabled, fuerza.puntos >= current {
            shake?.cancel()
            current = fuerza.puntos
            shake = Task { @MainActor in
                for paso in 0..<fuerza.pasos {
                    // Saltos secos en múltiplos de 3 pt, cada vez más cortos.
                    let resto = 1 - CGFloat(paso) / CGFloat(fuerza.pasos)
                    let a = max(3, (fuerza.puntos * resto / 3).rounded() * 3)
                    offset = CGSize(width: paso.isMultiple(of: 2) ? a : -a, height: [0, a, 0, -a][paso % 4])
                    try? await Task.sleep(for: .milliseconds(33))
                    if Task.isCancelled { return }
                }
                offset = .zero
                current = 0
            }
        }
        if let color {
            glow?.cancel()
            glow = Task { @MainActor in
                // Un solo encendido: nada de parpadeos rápidos a pantalla completa.
                marco = color
                try? await Task.sleep(for: .milliseconds(180))
                if Task.isCancelled { return }
                marco = nil
            }
        }
    }

    /// Al salir de una partida no debe quedar nada encendido.
    static func reset() {
        shared.shake?.cancel(); shared.glow?.cancel()
        shared.offset = .zero; shared.marco = nil; shared.current = 0
    }
}

extension View {
    /// Aplica la sacudida al juego y dibuja el marco del destello por encima. Ya lo pone `GameHostView`.
    func recibeImpactos() -> some View { modifier(ImpactoModifier()) }
}

private struct ImpactoModifier: ViewModifier {
    private var impacto: Impacto { .shared }

    func body(content: Content) -> some View {
        content
            .offset(impacto.offset)
            .overlay {
                if let color = impacto.marco {
                    Rectangle().strokeBorder(color, lineWidth: 9)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .transaction { $0.animation = nil }
            .onDisappear { Impacto.reset() }
    }
}
