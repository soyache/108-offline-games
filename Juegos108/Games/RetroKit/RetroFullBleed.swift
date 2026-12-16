import SwiftUI

/// Lector de tamaño que ocupa TODA la pantalla (también bajo la cámara y las esquinas) y además
/// dice cuánto mide la zona segura, para dibujar el juego de borde a borde y poner los controles
/// y el marcador donde se puedan tocar y leer.
///
/// SwiftUI informa márgenes en cero dentro de `.ignoresSafeArea()`, por eso se comparan los dos marcos.
struct RetroFullBleed<Content: View>: View {
    @ViewBuilder var content: (_ proxy: GeometryProxy, _ insets: EdgeInsets) -> Content

    var body: some View {
        GeometryReader { outer in
            let safe = outer.frame(in: .global)
            GeometryReader { proxy in
                let full = proxy.frame(in: .global)
                let insets = EdgeInsets(
                    top: max(0, safe.minY - full.minY),
                    leading: max(0, safe.minX - full.minX),
                    bottom: max(0, full.maxY - safe.maxY),
                    trailing: max(0, full.maxX - safe.maxX)
                )
                content(proxy, insets)
            }
            .ignoresSafeArea()
        }
    }
}
