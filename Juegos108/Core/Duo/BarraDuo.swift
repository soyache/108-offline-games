import SwiftUI

// MARK: - iPhone Duo plegado: barra lateral del sistema
//
// Con el Duo cerrado, iOS 27.1+ pone la barra de navegación en vertical, en un costado, y
// reserva esa franja aunque la app no la use. `barraLateral` dice si la hay; si la hay, los
// botones de la pantalla van ahí con `.barraDuo([...])` y no se dibujan dentro del juego.
// En cualquier otra postura (o en otro iPhone) vale `false` y todo queda como siempre.

extension EnvironmentValues {
    /// `true` si el sistema tiene su barra vertical al costado (iPhone Duo plegado).
    @Entry var barraLateral = false
}

/// Un botón que vive en la barra lateral o, si no la hay, dentro de la pantalla.
struct AccionBarra {
    let titulo: String
    let simbolo: String
    /// Texto debajo del ícono en la barra, si el título es muy largo para ella.
    var corto: String? = nil
    var color: Color = .white
    var encendido = false
    var habilitado = true
    let accion: () -> Void

    /// La barra del sistema no redibuja un botón que cambia por dentro: con otro estado es otro botón.
    fileprivate var estado: String { "\(titulo)|\(simbolo)|\(encendido)|\(habilitado)" }
}

extension View {
    /// Va en el contenido de un `NavigationStack`: muestra la barra del sistema solo si es la lateral
    /// y avisa a las vistas de adentro con `barraLateral`.
    func conBarraDuo() -> some View { modifier(ConBarraDuo()) }

    /// Agrega botones a la barra lateral. Sin barra lateral no hace nada.
    func barraDuo(_ acciones: [AccionBarra], lugar: ToolbarItemPlacement = .topBarTrailing) -> some View {
        modifier(BotonesBarraDuo(acciones: acciones, lugar: lugar))
    }

    /// Espacio arriba para el botón de salir, que con la barra lateral no hace falta.
    func dejaEspacioSalir() -> some View { modifier(EspacioSalir()) }

    /// Lee si hay barra lateral fuera de un `NavigationStack`.
    @ViewBuilder func detectaBarraDuo() -> some View {
        if #available(iOS 27.1, *) { modifier(LectorBarraDuo()) } else { self }
    }
}

@available(iOS 27.1, *)
private struct LectorBarraDuo: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var borde

    func body(content: Content) -> some View {
        content.environment(\.barraLateral, borde != nil)
    }
}

private struct ConBarraDuo: ViewModifier {
    func body(content: Content) -> some View {
        content.modifier(MuestraBarra()).detectaBarraDuo()
    }

    private struct MuestraBarra: ViewModifier {
        @Environment(\.barraLateral) private var barraLateral

        func body(content: Content) -> some View {
            content
                .navigationBarBackButtonHidden()
                .navigationBarTitleDisplayMode(.inline)
                .toolbarVisibility(barraLateral ? .visible : .hidden, for: .navigationBar, .bottomBar)
        }
    }
}

private struct BotonesBarraDuo: ViewModifier {
    let acciones: [AccionBarra]
    let lugar: ToolbarItemPlacement
    @Environment(\.barraLateral) private var barraLateral
    @State private var estuvoAlFondo = false
    /// Al volver del fondo el sistema deja en blanco los botones de la barra: con otro número son botones nuevos.
    @State private var vuelta = 0

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.toolbar {
                if barraLateral {
                    ForEach(acciones.map { (id: "\($0.estado)|\(vuelta)", accion: $0) }, id: \.id) { boton in
                        ToolbarItem(placement: lugar) { BotonBarra(accion: boton.accion) }
                            .sharedBackgroundVisibility(.hidden)
                            .axisBehavior(.verticalPreferred)
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                estuvoAlFondo = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                guard estuvoAlFondo else { return }
                estuvoAlFondo = false
                vuelta += 1
            }
        } else {
            content
        }
    }
}

/// Botón cuadrado de la línea Arcade 80 con su nombre debajo.
private struct BotonBarra: View {
    let accion: AccionBarra

    var body: some View {
        Button {
            Haptics.tap()
            Sonido.play(.toque)
            accion.accion()
        } label: {
            figura
        }
        .buttonStyle(.plain)
        .disabled(!accion.habilitado)
        .opacity(accion.habilitado ? 1 : 0.4)
        .accessibilityLabel(accion.titulo)
        .accessibilityAddTraits(accion.encendido ? .isSelected : [])
    }

    private var figura: some View {
        VStack(spacing: 4) {
            ArcadeSymbol(systemName: accion.simbolo)
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(accion.encendido ? .black : accion.color)
                .frame(width: 44, height: 44)
                .arcadeFrame(accion.color, fill: accion.encendido ? accion.color : .black)
            Text(accion.corto ?? accion.titulo)
                .font(Arcade.font(10))
                .foregroundStyle(accion.color)
                .lineLimit(1)
                .fixedSize()
        }
        .contentShape(Rectangle())
    }
}

private struct EspacioSalir: ViewModifier {
    @Environment(\.barraLateral) private var barraLateral

    func body(content: Content) -> some View {
        content.padding(.top, barraLateral ? 8 : 44)
    }
}
