import SwiftUI

extension View {
    /// Dibuja la vista en píxeles gordos de `block` puntos, como una pantalla de baja resolución.
    ///
    /// Es para canchas y tableros (`Canvas`, fichas, cartas). Los gestos siguen funcionando.
    /// No lo uses sobre textos de menos de 30 pt: ponlos por fuera con `Arcade.font`.
    /// La vista debe tener un tamaño definido por su contenedor (ocupa todo el que le den).
    func pixelated(_ block: CGFloat = 3) -> some View {
        modifier(Pixelado(block: block))
    }
}

private struct Pixelado: ViewModifier {
    let block: CGFloat
    @Environment(\.giroDeMesa) private var giro

    func body(content: Content) -> some View {
        if giro == 0 {
            PixelatedHost(block: block, content: content)
        } else {
            // La capa rasterizada se recorta si un ancestro la gira 90°: se endereza la capa y se gira lo de adentro.
            Girado(grados: -giro) {
                PixelatedHost(block: block, content: Girado(grados: giro) { content })
            }
        }
    }
}

/// Aloja el contenido en una capa que la GPU rasteriza en chico y amplía sin suavizar.
private struct PixelatedHost<Content: View>: UIViewControllerRepresentable {
    let block: CGFloat
    let content: Content

    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: wrapped(context))
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        host.view.layer.shouldRasterize = true
        host.view.layer.magnificationFilter = .nearest
        host.view.layer.minificationFilter = .nearest
        host.view.layer.rasterizationScale = 1 / block
        return host
    }

    func updateUIViewController(_ host: UIHostingController<AnyView>, context: Context) {
        host.rootView = wrapped(context)
        host.view.layer.rasterizationScale = 1 / block
    }

    private func wrapped(_ context: Context) -> AnyView {
        AnyView(content.environment(\.self, context.environment))
    }
}
