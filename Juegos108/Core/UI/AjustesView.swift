import SwiftUI

/// Ajustes de la app: sonido y giro de la pantalla.
struct AjustesView: View {
    /// Lugar de esta pantalla en la navegación del catálogo (ningún juego usa este `id`).
    static let ruta = "ajustes"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                ArcadeHeader(title: "Ajustes") { dismiss() }
                    .padding(.horizontal, -16)
                seccion("Sonido") { BotonSonido(conTexto: true) }
                seccion("Giro de la pantalla") {
                    ForEach(ModoGiro.allCases) { opcion($0) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .conBarraDuo()
    }

    private func seccion<C: View>(_ titulo: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(titulo)
                .font(Arcade.font(20))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func opcion(_ modo: ModoGiro) -> some View {
        let elegido = Giro.shared.modo == modo
        return Button {
            Haptics.selection()
            Sonido.play(.seleccion)
            Giro.shared.modo = modo
        } label: {
            HStack(spacing: 14) {
                Rectangle()
                    .fill(elegido ? Arcade.yellow : .black)
                    .frame(width: 12, height: 12)
                    .padding(5)
                    .arcadeFrame(elegido ? Arcade.yellow : Arcade.gray, fill: .clear)
                VStack(alignment: .leading, spacing: 6) {
                    Text(modo.titulo)
                        .font(Arcade.font(17))
                        .foregroundStyle(elegido ? Arcade.yellow : .white)
                    Text(modo.detalle)
                        .font(Arcade.body)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .arcadeFrame(elegido ? Arcade.yellow : Arcade.darkGray)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(elegido ? .isSelected : [])
    }
}
