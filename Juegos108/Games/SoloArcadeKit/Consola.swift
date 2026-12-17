import SwiftUI

// MARK: - Controles de consola
//
// Los juegos arcade de un jugador se juegan como en una consola de bolsillo:
// - Teléfono de pie (o el Duo como laptop): "de bolsillo". Pantalla arriba con su marco y,
//   abajo, la cruceta a la izquierda y los botones A/B a la derecha.
// - Teléfono acostado (también el Duo abierto o como libro): "de mandos". Cruceta en el mando
//   izquierdo, botones y marcador en el mando derecho y la cancha en medio, aunque caiga
//   sobre el pliegue (Héctor lo prefiere así a partir la cancha).

/// Un botón redondo de la consola (A, B…). Avisa al motor al apretar y al soltar.
struct ConsolaBoton {
    let boton: SoloArcadeButton
    /// Letra grande del botón: "A", "B".
    let letra: String
    /// Qué hace, debajo del botón: "Disparar".
    let texto: String
    var color: Color = Arcade.red
}

/// Qué lleva la consola de un juego.
struct ConsolaMandos {
    /// Cruceta de 4 direcciones. Los juegos que solo van de lado ignoran arriba y abajo.
    var cruceta = true
    var colorCruceta: Color = .white
    var nombreArriba = "Arriba"
    var nombreAbajo = "Abajo"
    /// De 0 a 2 botones; el primero es el principal (A, a la derecha y más arriba).
    var botones: [ConsolaBoton] = []
}

/// Dónde va cada cosa en la consola.
struct ConsolaPlan: Equatable {
    enum Forma: Equatable {
        /// De pie: pantalla arriba, cruceta y botones abajo.
        case bolsillo
        /// Acostado: un mando a cada lado de la cancha.
        case mandos
    }

    var forma: Forma = .bolsillo
    var field: CGRect = .zero
    var hud: CGRect = .zero
    var pad: CGRect = .zero
    var botones: CGRect = .zero
    /// Marco de la pantalla (bolsillo) o de cada mando (mandos), solo de adorno.
    var marcoPantalla: CGRect = .zero
    var mandoIzquierdo: CGRect = .zero
    var mandoDerecho: CGRect = .zero
    var hudVertical = false

    static let exitButtonSpace: CGFloat = 66
    static func stripHeight(width: CGFloat) -> CGFloat { width >= 600 ? 74 : 50 }

    /// `aspect`: ancho / alto de la cancha. `salir`: espacio para el botón de salir arriba a la izquierda.
    init(size: CGSize, fold: CGRect?, aspect: CGFloat = 2.0 / 3.0, salir: CGFloat = Self.exitButtonSpace) {
        guard size.width > 0, size.height > 0 else { return }
        let r = CGRect(origin: .zero, size: size)
        let gap: CGFloat = 10

        // El Duo como laptop: la pantalla en la mitad de arriba y los controles en la de abajo.
        if let fold, fold.intersects(r), !fold.isVerticalFold {
            let controles = CGRect(x: gap, y: fold.maxY + gap, width: size.width - gap * 2, height: max(0, size.height - fold.maxY - gap * 2))
            bolsillo(size: size, alto: max(0, fold.minY), controles: controles, salir: salir)
            return
        }

        if size.height >= size.width * 1.05 {
            let alto = min(max(size.height * 0.34, 170), 330, size.height * 0.45)
            let controles = CGRect(x: gap, y: size.height - alto, width: size.width - gap * 2, height: alto - gap)
            bolsillo(size: size, alto: controles.minY - gap, controles: controles, salir: salir)
        } else {
            mandos(size: size, aspect: aspect, salir: salir)
        }
    }

    /// Pantalla con marco arriba (marcador en una tira encima) y controles abajo.
    private mutating func bolsillo(size: CGSize, alto: CGFloat, controles: CGRect, salir: CGFloat) {
        forma = .bolsillo
        let gap: CGFloat = 10
        let strip = Self.stripHeight(width: size.width)
        hud = CGRect(x: salir, y: 0, width: max(0, size.width - salir - gap), height: strip)
        marcoPantalla = CGRect(x: gap, y: hud.maxY + 4, width: size.width - gap * 2, height: max(0, alto - hud.maxY - 4))
        field = marcoPantalla.insetBy(dx: 9, dy: 9)
        // Cruceta a la izquierda (cuadrada) y botones a la derecha, como en la consola.
        let lado = min(controles.width * 0.5, controles.height)
        pad = CGRect(x: controles.minX, y: controles.minY, width: lado, height: controles.height)
        botones = CGRect(x: pad.maxX, y: controles.minY, width: max(0, controles.maxX - pad.maxX), height: controles.height)
    }

    /// Un mando a cada lado: cruceta a la izquierda; marcador y botones a la derecha.
    private mutating func mandos(size: CGSize, aspect: CGFloat, salir: CGFloat) {
        forma = .mandos
        hudVertical = true
        let gap: CGFloat = 10
        let alto = size.height - gap * 2
        let minimo = min(150, size.width * 0.28)
        let anchoCancha = min(alto * aspect, size.width - gap * 4 - minimo * 2)
        let mando = max(minimo, (size.width - anchoCancha - gap * 4) / 2)
        mandoIzquierdo = CGRect(x: gap, y: gap, width: mando, height: alto)
        mandoDerecho = CGRect(x: size.width - gap - mando, y: gap, width: mando, height: alto)
        field = CGRect(x: mandoIzquierdo.maxX + gap, y: gap, width: max(0, mandoDerecho.minX - mandoIzquierdo.maxX - gap * 2), height: alto)
        marcoPantalla = field

        let arriba = max(salir, gap)
        pad = CGRect(x: mandoIzquierdo.minX, y: arriba, width: mando, height: max(0, mandoIzquierdo.maxY - arriba))
        let altoHUD = min(max(alto * 0.36, 120), 250)
        hud = CGRect(x: mandoDerecho.minX, y: gap, width: mando, height: altoHUD)
        botones = CGRect(x: mandoDerecho.minX, y: hud.maxY + gap, width: mando, height: max(0, mandoDerecho.maxY - hud.maxY - gap))
    }

    /// Lado de la cruceta para su espacio.
    var tamanoCruceta: CGFloat {
        min(min(pad.width, pad.height) * (forma == .mandos ? 0.86 : 0.9), 230)
    }

    /// Diámetro de cada botón para cuántos son.
    func tamanoBoton(cuantos: Int) -> CGFloat {
        let lado = min(botones.width, botones.height)
        return cuantos > 1 ? min(lado * 0.42, 104) : min(lado * 0.56, 124)
    }
}

// MARK: - Cruceta

/// Cruceta de una pieza: el dedo puede rodar de una dirección a otra sin levantarse.
struct ConsolaCruceta: View {
    let tamano: CGFloat
    var color: Color = .white
    var nombreArriba = "Arriba"
    var nombreAbajo = "Abajo"
    let alApretar: (SoloArcadeButton) -> Void
    let alSoltar: (SoloArcadeButton) -> Void

    @State private var actual: SoloArcadeButton?
    @GestureState private var tocando = false

    var body: some View {
        Canvas { ctx, size in
            ConsolaCruceta.dibuja(ctx, lado: min(size.width, size.height), color: color, apretado: actual)
        }
        .frame(width: tamano, height: tamano)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($tocando) { _, t, _ in t = true }
                .onChanged { value in cambia(a: direccion(value.location)) }
                .onEnded { _ in cambia(a: nil) }
        )
        .onChange(of: tocando) { _, t in if !t { cambia(a: nil) } }
        .onDisappear { cambia(a: nil) }
        .accessibilityElement()
        .accessibilityLabel("Cruceta")
        .accessibilityAction(named: nombreArriba) { toque(.up) }
        .accessibilityAction(named: nombreAbajo) { toque(.down) }
        .accessibilityAction(named: "Izquierda") { toque(.left) }
        .accessibilityAction(named: "Derecha") { toque(.right) }
    }

    private func toque(_ boton: SoloArcadeButton) {
        alApretar(boton)
        alSoltar(boton)
    }

    /// Dirección según dónde está el dedo; en el centro se queda la que había.
    private func direccion(_ p: CGPoint) -> SoloArcadeButton? {
        let dx = p.x - tamano / 2
        let dy = p.y - tamano / 2
        if hypot(dx, dy) < tamano * 0.12 { return actual }
        return abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
    }

    private func cambia(a nueva: SoloArcadeButton?) {
        guard nueva != actual else { return }
        if let actual { alSoltar(actual) }
        actual = nueva
        if let nueva {
            Haptics.tap()
            alApretar(nueva)
        }
    }

    /// Cruz de una sola pieza, borde de color, flechas de píxel y el brazo apretado relleno.
    static func dibuja(_ ctx: GraphicsContext, lado s: CGFloat, color: Color, apretado: SoloArcadeButton?) {
        let a = (s / 3).rounded()
        let b = s - a * 2
        let borde = max(3, (s / 40).rounded())
        var cruz = Path()
        cruz.addLines([
            CGPoint(x: a, y: 0), CGPoint(x: a + b, y: 0), CGPoint(x: a + b, y: a), CGPoint(x: s, y: a),
            CGPoint(x: s, y: a + b), CGPoint(x: a + b, y: a + b), CGPoint(x: a + b, y: s), CGPoint(x: a, y: s),
            CGPoint(x: a, y: a + b), CGPoint(x: 0, y: a + b), CGPoint(x: 0, y: a), CGPoint(x: a, y: a),
        ])
        cruz.closeSubpath()
        ctx.fill(cruz, with: .color(Color(hex: 0x15172A)))

        let brazos: [(SoloArcadeButton, CGRect)] = [
            (.up, CGRect(x: a, y: 0, width: b, height: a)),
            (.down, CGRect(x: a, y: a + b, width: b, height: a)),
            (.left, CGRect(x: 0, y: a, width: a, height: b)),
            (.right, CGRect(x: a + b, y: a, width: a, height: b)),
        ]
        for (boton, rect) in brazos {
            let encendido = boton == apretado
            if encendido { ctx.fill(Path(rect), with: .color(color)) }
            ctx.fill(flecha(boton, en: rect), with: .color(encendido ? .black : color))
        }
        // Hoyito del centro.
        let hoyo = a * 0.36
        ctx.fill(Path(CGRect(x: s / 2 - hoyo / 2, y: s / 2 - hoyo / 2, width: hoyo, height: hoyo)), with: .color(Arcade.darkGray))
        ctx.stroke(cruz, with: .color(color), style: StrokeStyle(lineWidth: borde, lineJoin: .miter))
    }

    /// Triángulo de píxeles gordos que apunta hacia afuera.
    private static func flecha(_ boton: SoloArcadeButton, en rect: CGRect) -> Path {
        let px = max(3, (min(rect.width, rect.height) / 10).rounded())
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        // Tres escalones: 5, 3 y 1 píxeles de ancho.
        for (i, ancho) in [5, 3, 1].enumerated() {
            let w = CGFloat(ancho) * px
            let off = (CGFloat(i) - 1) * px
            switch boton {
            case .up: p.addRect(CGRect(x: c.x - w / 2, y: c.y - off - px / 2, width: w, height: px))
            case .down: p.addRect(CGRect(x: c.x - w / 2, y: c.y + off - px / 2, width: w, height: px))
            case .left: p.addRect(CGRect(x: c.x - off - px / 2, y: c.y - w / 2, width: px, height: w))
            default: p.addRect(CGRect(x: c.x + off - px / 2, y: c.y - w / 2, width: px, height: w))
            }
        }
        return p
    }
}

// MARK: - Botones A/B

/// Círculo hecho de píxeles (escalones), para que los botones redondos sigan el estilo Arcade 80.
struct ConsolaCirculoPixel: Shape {
    var celdas = 12

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let lado = min(rect.width, rect.height)
        let celda = lado / CGFloat(celdas)
        let origen = CGPoint(x: rect.midX - lado / 2, y: rect.midY - lado / 2)
        let radio = CGFloat(celdas) / 2
        for fila in 0..<celdas {
            // Cada fila es un solo rectángulo: de la primera a la última celda dentro del círculo.
            let y = CGFloat(fila) + 0.5 - radio
            let medio = (radio * radio - y * y).squareRoot()
            let desde = (radio - medio).rounded()
            let hasta = (radio + medio).rounded()
            guard hasta > desde else { continue }
            p.addRect(CGRect(x: origen.x + desde * celda, y: origen.y + CGFloat(fila) * celda,
                             width: (hasta - desde) * celda, height: celda))
        }
        return p
    }
}

/// Botón redondo de consola: letra grande y lo que hace debajo. Se puede mantener presionado.
struct ConsolaBotonVista: View {
    let boton: ConsolaBoton
    let diametro: CGFloat
    let alApretar: () -> Void
    let alSoltar: () -> Void

    @State private var abajo = false
    @GestureState private var tocando = false

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                ConsolaCirculoPixel().fill(boton.color)
                ConsolaCirculoPixel().fill(abajo ? boton.color : .black).padding(max(4, diametro * 0.07))
                Text(boton.letra)
                    .font(Arcade.font(diametro * 0.4))
                    .foregroundStyle(abajo ? .black : boton.color)
            }
            .frame(width: diametro, height: diametro)
            .offset(y: abajo ? 2 : 0)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($tocando) { _, t, _ in t = true }
                    .onChanged { _ in
                        guard !abajo else { return }
                        abajo = true
                        Haptics.tap()
                        alApretar()
                    }
                    .onEnded { _ in suelta() }
            )
            .onChange(of: tocando) { _, t in if !t { suelta() } }
            .onDisappear(perform: suelta)
            Text(boton.texto.uppercased())
                .font(Arcade.font(diametro >= 80 ? 13 : 10))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement()
        .accessibilityLabel(boton.texto)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            alApretar()
            alSoltar()
        }
    }

    private func suelta() {
        guard abajo else { return }
        abajo = false
        alSoltar()
    }
}

/// Uno o dos botones: con dos, en diagonal como en la consola (A arriba a la derecha, B abajo a la izquierda).
struct ConsolaBotonera<Engine: SoloArcadeEngine>: View {
    let engine: Engine
    let botones: [ConsolaBoton]
    let diametro: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                ForEach(Array(botones.prefix(2).enumerated()), id: \.offset) { i, boton in
                    ConsolaBotonVista(boton: boton, diametro: diametro,
                                      alApretar: { engine.press(boton.boton) },
                                      alSoltar: { engine.release(boton.boton) })
                        .position(posicion(i, total: min(botones.count, 2), w: w, h: h))
                }
            }
        }
    }

    private func posicion(_ i: Int, total: Int, w: CGFloat, h: CGFloat) -> CGPoint {
        guard total > 1 else { return CGPoint(x: w / 2, y: h / 2) }
        let dx = min(diametro * 0.62, w * 0.25)
        let dy = min(diametro * 0.42, h * 0.2)
        return i == 0 ? CGPoint(x: w / 2 + dx, y: h / 2 - dy) : CGPoint(x: w / 2 - dx, y: h / 2 + dy)
    }
}

// MARK: - Cuerpo de la consola

/// Adornos que no se tocan: el marco de la pantalla (con su foquito) o el contorno de cada mando.
struct ConsolaCuerpo: View {
    let plan: ConsolaPlan

    var body: some View {
        ZStack(alignment: .topLeading) {
            switch plan.forma {
            case .bolsillo:
                Rectangle()
                    .strokeBorder(Arcade.darkGray, lineWidth: 5)
                    .frame(width: plan.marcoPantalla.width, height: plan.marcoPantalla.height)
                    .position(x: plan.marcoPantalla.midX, y: plan.marcoPantalla.midY)
            case .mandos:
                mando(plan.mandoIzquierdo, Arcade.cyan)
                mando(plan.mandoDerecho, Arcade.red)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func mando(_ rect: CGRect, _ color: Color) -> some View {
        Rectangle()
            .strokeBorder(color.opacity(0.55), style: StrokeStyle(lineWidth: 3, dash: [6, 6]))
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }
}
