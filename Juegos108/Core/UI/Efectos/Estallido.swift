import SwiftUI

/// Estallidos sobre un tablero hecho con vistas. El juego guarda uno y lanza; la vista lo muestra:
///
/// ```swift
/// @ObservationIgnored let fx = FxTablero()                       // en el juego
/// fx.lanza(casilla: 12, columnas: 8, filas: 8, color: .red)      // al capturar
/// tablero.frame(width: lado, height: lado).estallidos(game.fx)   // en la vista
/// ```
@MainActor
@Observable
final class FxTablero {
    private struct Pedido { let punto: UnitPoint; let color: Color; let cantidad: Int; let alcance: CGFloat }

    /// Solo hay reloj mientras algo vuela: un tablero quieto no gasta batería.
    fileprivate private(set) var activo = false
    @ObservationIgnored private let chispas = Chispas()
    @ObservationIgnored private var pedidos: [Pedido] = []
    @ObservationIgnored private var apagado: Task<Void, Never>?

    /// `punto` va de 0 a 1 sobre el tablero. `alcance` es una fracción de su lado menor.
    func lanza(en punto: UnitPoint, color: Color, cantidad: Int = 16, alcance: CGFloat = 0.14) {
        pedidos.append(Pedido(punto: punto, color: color, cantidad: cantidad, alcance: alcance))
        activo = true
        apagado?.cancel()
        apagado = Task {
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            activo = false
            chispas.limpia()
            pedidos.removeAll()
        }
    }

    func lanza(casilla i: Int, columnas: Int, filas: Int, color: Color, cantidad: Int = 16, alcance: CGFloat = 0.14) {
        guard columnas > 0, filas > 0 else { return }
        lanza(
            en: UnitPoint(x: (CGFloat(i % columnas) + 0.5) / CGFloat(columnas), y: (CGFloat(i / columnas) + 0.5) / CGFloat(filas)),
            color: color, cantidad: cantidad, alcance: alcance
        )
    }

    fileprivate func cuadro(_ ctx: GraphicsContext, tablero: CGSize, now: Date) {
        for p in pedidos {
            let c = CGPoint(x: p.punto.x * tablero.width, y: p.punto.y * tablero.height)
            let r = p.alcance * min(tablero.width, tablero.height)
            chispas.estallido(en: c, color: p.color, cantidad: p.cantidad, velocidad: r * 4, lado: max(4, r * 0.11), vida: 0.6)
            chispas.onda(en: c, color: p.color, radio: r * 0.7)
        }
        pedidos.removeAll()
        chispas.avanza(hasta: now)
        chispas.dibuja(ctx)
    }
}

extension View {
    /// Dibuja los estallidos de `fx` encima de esta vista, que debe medir justo lo que mide el tablero.
    func estallidos(_ fx: FxTablero) -> some View {
        overlay {
            if fx.activo {
                GeometryReader { proxy in
                    // Las chispas pueden salirse un poco del tablero.
                    let margen: CGFloat = 60
                    TimelineView(.animation) { timeline in
                        Canvas { [date = timeline.date] ctx, _ in
                            var c = ctx
                            c.translateBy(x: margen, y: margen)
                            fx.cuadro(c, tablero: proxy.size, now: date)
                        }
                    }
                    .frame(width: proxy.size.width + margen * 2, height: proxy.size.height + margen * 2)
                    .offset(x: -margen, y: -margen)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

/// Un estallido suelto: se reproduce una vez al aparecer. `alTerminar` sirve para quitarlo.
struct EstallidoView: View {
    var color: Color
    var cantidad = 16
    var alcance: CGFloat = 60
    var alTerminar: () -> Void = {}
    @State private var fx = Chispas()
    @State private var acabado = false

    var body: some View {
        TimelineView(.animation(paused: acabado)) { timeline in
            Canvas { [date = timeline.date] ctx, size in
                fx.avanza(hasta: date)
                var c = ctx
                c.translateBy(x: size.width / 2, y: size.height / 2)
                fx.dibuja(c)
            }
        }
        .onAppear {
            fx.estallido(en: .zero, color: color, cantidad: cantidad, velocidad: alcance * 3.2, lado: 5, vida: 0.55)
            fx.onda(en: .zero, color: color, radio: alcance * 0.55)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            fx.limpia()
            acabado = true
            alTerminar()
        }
    }
}

/// Lluvia de cuadritos para celebrar. Con "Reducir movimiento" se queda quieta.
struct ConfetiPixel: View {
    var colors: [Color] = [Arcade.red, Arcade.yellow, Arcade.green, Arcade.cyan, Arcade.magenta, Arcade.orange]
    @State private var inicio = Date.now
    @Environment(\.accessibilityReduceMotion) private var quieto

    private struct Papel { let x, desfase, velocidad, vaiven: Double; let lado: CGFloat; let color: Int }
    private static let papeles: [Papel] = {
        var rng = SoloArcadeRandom(seed: 108)
        return (0..<90).map { _ in
            Papel(
                x: .random(in: 0...1, using: &rng), desfase: .random(in: 0...1.6, using: &rng),
                velocidad: .random(in: 0.32...0.7, using: &rng), vaiven: .random(in: 1...4, using: &rng),
                lado: [6, 6, 9].randomElement(using: &rng)!, color: .random(in: 0..<6, using: &rng)
            )
        }
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: quieto)) { timeline in
            Canvas { [date = timeline.date] ctx, size in
                let t = quieto ? 1.4 : date.timeIntervalSince(inicio)
                for p in Self.papeles {
                    let caida = (t - p.desfase) * p.velocidad
                    guard caida > 0, caida < 3 else { continue }
                    let y = caida.truncatingRemainder(dividingBy: 1.05) * size.height
                    let x = p.x * size.width + sin(t * p.vaiven) * 10
                    // Cae a saltos de 3 pt y "gira" cambiando de ancho.
                    let ancho = Int(t * 7 + p.x * 10).isMultiple(of: 2) ? p.lado : p.lado / 2
                    let rect = CGRect(x: (x / 3).rounded() * 3, y: (y / 3).rounded() * 3, width: ancho, height: p.lado)
                    ctx.fill(Path(rect), with: .color(colors[p.color % colors.count]))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
