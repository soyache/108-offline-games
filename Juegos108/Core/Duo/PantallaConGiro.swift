import SwiftUI
import UIKit

/// Aloja una partida y le responde al sistema qué giros se permiten (`Giro`).
///
/// Hace falta una clase propia porque con el iPhone Duo abierto iOS ignora `supportedInterfaceOrientations`
/// y solo respeta `prefersInterfaceOrientationLocked`, que SwiftUI no ofrece.
final class PantallaConGiro<Content: View>: UIHostingController<Content> {
    var alCerrarse: (() -> Void)?

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { Giro.shared.permitidas }

    @available(iOS 26.0, *)
    override var prefersInterfaceOrientationLocked: Bool { Giro.shared.estaBloqueado }

    @available(iOS 26.0, *)
    override var childForInterfaceOrientationLock: UIViewController? { nil }

    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        // Girar no cambia el área; abrir o cerrar el Duo sí (se pasa a la otra pantalla).
        let antes = view.bounds.width * view.bounds.height
        let ahora = size.width * size.height
        let seCerro = antes > 0 && ahora < antes * 0.75
        let seAbrio = antes > 0 && ahora > antes / 0.75
        coordinator.animate(alongsideTransition: nil) { _ in
            Giro.shared.cambioDePantalla(seCerro: seCerro, seAbrio: seAbrio)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed { alCerrarse?() }
    }
}

extension View {
    /// Como `fullScreenCover(item:)`, pero el contenido puede bloquear el giro de la pantalla.
    /// No hereda el entorno: lo que el juego necesite (los perfiles) hay que pasárselo en `content`.
    func pantallaDeJuego<Item: Identifiable, C: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> C) -> some View {
        background(PresentaJuego(item: item, content: content).accessibilityHidden(true))
    }

    /// Mantiene al día `scenePhase`, que no llega a una pantalla presentada con UIKit.
    func sigueLaEscena() -> some View { modifier(SigueLaEscena()) }
}

private struct SigueLaEscena: ViewModifier {
    @State private var fase = ScenePhase.active

    func body(content: Content) -> some View {
        content
            .environment(\.scenePhase, fase)
            .onReceive(aviso(UIApplication.didBecomeActiveNotification)) { _ in fase = .active }
            .onReceive(aviso(UIApplication.willResignActiveNotification)) { _ in fase = .inactive }
            .onReceive(aviso(UIApplication.didEnterBackgroundNotification)) { _ in fase = .background }
            .onReceive(aviso(UIApplication.willEnterForegroundNotification)) { _ in fase = .inactive }
    }

    private func aviso(_ nombre: Notification.Name) -> NotificationCenter.Publisher {
        NotificationCenter.default.publisher(for: nombre)
    }
}

private struct PresentaJuego<Item: Identifiable, C: View>: UIViewControllerRepresentable {
    @Binding var item: Item?
    let content: (Item) -> C

    func makeUIViewController(context: Context) -> Ancla { Ancla() }

    func updateUIViewController(_ ancla: Ancla, context: Context) {
        guard let item else {
            ancla.pendiente = nil
            ancla.mostrado = nil
            return
        }
        // Se redibuja también con la partida abierta: cada una se presenta una sola vez.
        guard ancla.mostrado != AnyHashable(item.id) else { return }
        ancla.mostrado = AnyHashable(item.id)
        ancla.pendiente = {
            let pantalla = PantallaConGiro(
                rootView: content(item).preferredColorScheme(.dark).tint(Theme.accent).sigueLaEscena()
            )
            pantalla.modalPresentationStyle = .fullScreen
            pantalla.view.backgroundColor = .black
            pantalla.alCerrarse = { self.item = nil }
            return pantalla
        }
        ancla.presenta()
    }

    /// Desde aquí se presenta el juego, en cuanto la pantalla esté a la vista.
    final class Ancla: UIViewController {
        var pendiente: (() -> UIViewController)?
        var mostrado: AnyHashable?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            presenta()
        }

        func presenta() {
            guard pendiente != nil else { return }
            Task { @MainActor in
                guard let pendiente, viewIfLoaded?.window != nil, presentedViewController == nil else { return }
                self.pendiente = nil
                present(pendiente(), animated: true)
            }
        }
    }
}
