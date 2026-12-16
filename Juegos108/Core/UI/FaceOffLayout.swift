import SwiftUI

/// Duelo "cara a cara" con controles propios para cada jugador: el teléfono en la mesa,
/// un jugador en cada extremo y una escena compartida en medio.
///
/// - Pantalla alta (o iPhone Duo doblado como laptop): jugador 1 arriba (girado 180°),
///   escena al centro y jugador 0 abajo.
/// - Pantalla ancha (o iPhone Duo doblado como libro): jugador 0 a la izquierda,
///   escena al centro y jugador 1 a la derecha. Entre dos personas, cada panel mira a su extremo.
///
/// Con el pliegue activo, la escena (que no tiene controles) queda sobre el pliegue y cada
/// panel de controles en su propia mitad. Lo usan Piedra papel o tijera y Penales.
struct FaceOffLayout<Panel: View, Scene: View>: View {
    /// Fracción del eje largo para la escena central.
    var sceneFraction: CGFloat = 0.3
    /// Fracción en pantalla ancha, si conviene otra (los paneles quedan altos y angostos).
    var wideSceneFraction: CGFloat? = nil
    /// Entre dos personas la mesa se acuesta con el teléfono; contra la computadora todo queda derecho.
    var entreDosPersonas = false
    @ViewBuilder var panel: (Int) -> Panel
    @ViewBuilder var scene: Scene
    @Environment(\.ladoDeSalir) private var ladoDeSalir

    var body: some View {
        if entreDosPersonas {
            MesaCaraACara { reparto }
        } else {
            reparto
        }
    }

    private var reparto: some View {
        GeometryReader { proxy in
            let fold = proxy.foldFrame
            let stacked: Bool = {
                if let fold { return !fold.isVerticalFold }
                return proxy.size.height >= proxy.size.width
            }()
            if stacked {
                let sceneH = proxy.size.height * sceneFraction
                let panelH = (proxy.size.height - sceneH) / 2
                VStack(spacing: 0) {
                    panel(1)
                        .padding(.horizontal, 12)
                        // Girado 180°: este "bottom" queda en la orilla de la pantalla, junto al botón de salir.
                        .padding(.bottom, ladoDeSalir == 0 ? 4 : 40)
                        .padding(.top, 4)
                        .frame(height: panelH)
                        .rotationEffect(.degrees(180))
                    scene
                        .frame(height: sceneH)
                    panel(0)
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                        .padding(.bottom, ladoDeSalir == 0 ? 40 : 4)
                        .frame(height: panelH)
                }
            } else {
                let sceneW = proxy.size.width * (wideSceneFraction ?? sceneFraction)
                let panelW = (proxy.size.width - sceneW) / 2
                HStack(spacing: 0) {
                    panel(0)
                        .padding(.horizontal, 10)
                        .dejaEspacioSalir()
                        .padding(.bottom, 8)
                        .frame(width: panelW)
                    scene
                        .frame(width: sceneW)
                    panel(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(width: panelW)
                }
            }
        }
    }
}
