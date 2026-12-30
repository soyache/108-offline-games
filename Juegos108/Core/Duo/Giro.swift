import Observation
import SwiftUI
import UIKit

/// Quién decide cómo se acomoda la pantalla al mover el teléfono.
enum ModoGiro: String, CaseIterable, Identifiable {
    /// En los menús gira; al empezar una partida se queda como estaba.
    case fijo
    case vertical
    case horizontal
    case automatico

    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .fijo: "Fijo al jugar"
        case .vertical: "Siempre vertical"
        case .horizontal: "Siempre acostado"
        case .automatico: "Automático"
        }
    }

    var detalle: String {
        switch self {
        case .fijo: "La partida se queda como la empezaste, aunque muevas el teléfono."
        case .vertical: "Las partidas siempre de pie."
        case .horizontal: "Las partidas siempre de lado."
        case .automatico: "La pantalla gira con el teléfono, también al jugar."
        }
    }

    func acepta(_ posicion: UIInterfaceOrientation) -> Bool {
        switch self {
        case .vertical: !posicion.isLandscape
        case .horizontal: posicion.isLandscape
        case .fijo, .automatico: true
        }
    }

    var mascara: UIInterfaceOrientationMask {
        switch self {
        case .vertical: .portrait
        case .horizontal: .landscape
        case .fijo, .automatico: .all
        }
    }
}

/// Giro de la pantalla: el modo elegido en Ajustes y el bloqueo mientras se juega.
///
/// Con el iPhone Duo abierto iOS deja bloquear la pantalla pero no cambiarla de posición. Ahí la app gira
/// ella misma la partida (`giroPropio`, lo aplica `GameHostView`).
@MainActor
@Observable
final class Giro {
    static let shared = Giro()
    static let key = "modoGiro"

    var modo: ModoGiro {
        didSet {
            defaults.set(modo.rawValue, forKey: Self.key)
            aplicar()
        }
    }
    /// La única posición permitida durante la partida, o `nil` si no está bloqueada.
    private(set) var fija: UIInterfaceOrientationMask?
    /// Grados que la app gira la partida por su cuenta (0, 90 o -90).
    private(set) var giroPropio: Double = 0
    /// Si con `giroPropio` la partida debe quedar acostada.
    private(set) var acostadaDeseada = false
    /// Se cambió de pantalla a media partida y se espera a que iOS la acomode para volver a fijarla.
    @ObservationIgnored private var reacomodando = false
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        modo = defaults.string(forKey: Self.key).flatMap(ModoGiro.init) ?? .fijo
    }

    var permitidas: UIInterfaceOrientationMask { fija ?? modo.mascara }
    var estaBloqueado: Bool { fija != nil }

    func empiezaPartida() { empiezaPartida(en: actual) }

    func empiezaPartida(en actual: UIInterfaceOrientation) {
        guard modo != .automatico else { return }
        poner(modo.acepta(actual) ? actual : contraria(de: actual), desde: actual)
    }

    func terminaPartida() {
        reacomodando = false
        fija = nil
        giroPropio = 0
        aplicar()
    }

    /// De vertical a acostado y al revés, sin mover el teléfono. Vale hasta salir de la partida.
    func girar() { girar(desde: actual) }

    func girar(desde actual: UIInterfaceOrientation) {
        if giroPropio != 0 {
            giroPropio = 0
        } else {
            poner(contraria(de: actual), desde: actual)
        }
    }

    /// Con el Duo cerrado a media partida: la partida pasa a vertical.
    func quedaDePie(en actual: UIInterfaceOrientation) {
        guard fija != nil else { return }
        poner(.portrait, desde: actual)
    }

    /// Termina el reacomodo de `cambioDePantalla`: la partida se queda en la posición que puso iOS.
    func vuelveAFijar(en actual: UIInterfaceOrientation) {
        guard reacomodando else { return }
        reacomodando = false
        fija = Self.mascara(actual)
        if let escena { avisar(escena) }
    }

    /// Le pide al sistema la posición de `permitidas`. En los menús con el Duo abierto iOS no hace caso.
    func aplicar() {
        guard let escena else { return }
        avisar(escena)
        guard fija == nil, !modo.acepta(actual) else { return }
        escena.requestGeometryUpdate(.iOS(interfaceOrientations: permitidas)) { _ in }
    }

    /// Al abrir o plegar el Duo iOS acomoda la pantalla por su cuenta: la partida se queda en la posición
    /// nueva, o vuelve a la elegida en Ajustes.
    ///
    /// Con "Fijo al jugar" y una partida en curso:
    /// - Al cerrar el Duo (`seCerro`) la partida pasa a vertical: la pantalla de afuera se agarra de pie, aunque
    ///   adentro se estuviera jugando acostado.
    /// - Al abrirlo (`seAbrio`) se suelta el bloqueo un momento para que iOS acomode la pantalla de adentro, y luego
    ///   se vuelve a fijar ahí.
    func cambioDePantalla(seCerro: Bool = false, seAbrio: Bool = false) {
        cambioDePantalla(seCerro: seCerro, seAbrio: seAbrio, en: actual)
    }

    func cambioDePantalla(seCerro: Bool, seAbrio: Bool, en actual: UIInterfaceOrientation) {
        if modo == .fijo, fija != nil || reacomodando {
            if seCerro {
                // Se espera a que iOS termine de pasar a la pantalla de afuera: antes rechaza el giro.
                reacomodando = false
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(400))
                    self.quedaDePie(en: self.actual)
                }
                return
            }
            if seAbrio {
                fija = nil
                giroPropio = 0
                reacomodando = true
                if let escena { avisar(escena) }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    self.vuelveAFijar(en: self.actual)
                }
                return
            }
        }
        guard let fija, !fija.contains(Self.mascara(actual)) else { return }
        giroPropio = 0
        empiezaPartida(en: actual)
    }

    private func poner(_ posicion: UIInterfaceOrientation, desde actual: UIInterfaceOrientation) {
        fija = Self.mascara(posicion)
        giroPropio = 0
        guard let escena else { return }
        avisar(escena)
        guard posicion != actual else { return }
        escena.requestGeometryUpdate(.iOS(interfaceOrientations: Self.mascara(posicion))) { _ in
            Task { @MainActor in self.girarPorMiCuenta(hacia: posicion) }
        }
    }

    /// El sistema no quiso: la pantalla se queda donde está y se gira la partida.
    private func girarPorMiCuenta(hacia posicion: UIInterfaceOrientation) {
        guard fija == Self.mascara(posicion), let escena else { return }
        fija = Self.mascara(actual)
        giroPropio = Self.diferencia(de: actual, a: posicion)
        acostadaDeseada = posicion.isLandscape
        avisar(escena)
    }

    /// Giro propio para un espacio de este tamaño. A veces iOS avisa que no gira y aun así gira (el Duo
    /// cerrado): si el espacio ya tiene la forma pedida no se gira otra vez, o la partida queda de cabeza.
    func giroNecesario(para tamano: CGSize) -> Double {
        guard giroPropio != 0, tamano.width > 0, tamano.height > 0 else { return 0 }
        return (tamano.width > tamano.height) == acostadaDeseada ? 0 : giroPropio
    }

    /// De pie si está acostada, y al revés.
    private func contraria(de actual: UIInterfaceOrientation) -> UIInterfaceOrientation {
        actual.isLandscape ? .portrait : .landscapeRight
    }

    static func diferencia(de actual: UIInterfaceOrientation, a posicion: UIInterfaceOrientation) -> Double {
        let giro = angulo(posicion) - angulo(actual)
        return giro > 180 ? giro - 360 : (giro <= -180 ? giro + 360 : giro)
    }

    /// Giro de la pantalla respecto al teléfono de pie, en el sentido del reloj.
    private static func angulo(_ o: UIInterfaceOrientation) -> Double {
        switch o {
        case .landscapeRight: 90
        case .portraitUpsideDown: 180
        case .landscapeLeft: -90
        default: 0
        }
    }

    static func mascara(_ o: UIInterfaceOrientation) -> UIInterfaceOrientationMask {
        switch o {
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        case .portraitUpsideDown: .portraitUpsideDown
        default: .portrait
        }
    }

    private var actual: UIInterfaceOrientation {
        guard let escena else { return .portrait }
        let dicha = escena.effectiveGeometry.interfaceOrientation
        guard #available(iOS 26.0, *) else { return dicha }
        return Self.posicion(dicha, en: escena.effectiveGeometry.coordinateSpace.bounds.size)
    }

    /// Con el Duo plegado iOS gira la pantalla pero sigue diciendo que está de pie: manda la forma de la pantalla.
    /// Sin ese dato la partida se giraba dos veces (iOS y `giroPropio`).
    static func posicion(_ dicha: UIInterfaceOrientation, en size: CGSize) -> UIInterfaceOrientation {
        guard size.width != size.height, (size.width > size.height) != dicha.isLandscape else { return dicha }
        return dicha.isLandscape ? .portrait : .landscapeRight
    }

    private var escena: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    private func avisar(_ escena: UIWindowScene) {
        for window in escena.windows {
            var vc = window.rootViewController
            while let actual = vc {
                actual.setNeedsUpdateOfSupportedInterfaceOrientations()
                if #available(iOS 26.0, *) { actual.setNeedsUpdateOfPrefersInterfaceOrientationLocked() }
                vc = actual.presentedViewController
            }
        }
    }
}

/// SwiftUI no tiene cómo limitar las posiciones de la pantalla: lo pregunta el sistema por aquí.
final class DelegadoApp: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Giro.shared.permitidas
    }
}

/// Para el aviso de pausa: cambia entre vertical y acostado sin depender de cómo se sostiene el teléfono.
struct BotonGirar: View {
    var body: some View {
        Button {
            Haptics.selection()
            Sonido.play(.seleccion)
            Giro.shared.girar()
        } label: {
            HStack(spacing: 10) {
                ArcadeSymbol(systemName: "arrow.clockwise").font(.system(size: 18, weight: .black))
                Text("Girar").font(Arcade.font(17))
            }
            .foregroundStyle(Arcade.cyan)
            .frame(maxWidth: .infinity, minHeight: 44)
            .arcadeFrame(Arcade.cyan)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Girar pantalla")
    }
}
