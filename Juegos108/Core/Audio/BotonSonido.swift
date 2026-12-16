import SwiftUI

/// Prende y apaga el sonido de toda la app.
struct BotonSonido: View {
    /// Con texto va dentro de un aviso; sin texto es el botón cuadrado del catálogo.
    var conTexto = false
    private var ajustes: AjustesSonido { .shared }

    var body: some View {
        let on = ajustes.activo
        Button {
            Haptics.selection()
            ajustes.activo.toggle()
            if ajustes.activo { Sonido.play(.moneda) }
        } label: {
            HStack(spacing: 10) {
                ArcadeSymbol(systemName: on ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 18, weight: .black))
                if conTexto {
                    Text(on ? "Sonido: sí" : "Sonido: no").font(Arcade.font(17))
                }
            }
            .foregroundStyle(on ? Arcade.cyan : Arcade.gray)
            .frame(minWidth: 44, maxWidth: conTexto ? .infinity : 44, minHeight: 44)
            .arcadeFrame(on ? Arcade.cyan : Arcade.gray)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sonido")
        .accessibilityValue(on ? "Activado" : "Apagado")
    }
}
