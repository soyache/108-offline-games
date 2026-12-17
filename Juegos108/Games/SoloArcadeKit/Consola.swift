import SwiftUI

// MARK: - Controles de consola
//
// Los juegos arcade de un jugador se juegan como en una consola de bolsillo:
// - Teléfono de pie (o el Duo como laptop): "de bolsillo". Pantalla arriba con su marco y,
//   abajo, la palanca a la izquierda y los botones A/B a la derecha.
// - Teléfono acostado (también el Duo abierto o como libro): "de mandos". Palanca en el mando
//   izquierdo, botones y marcador en el mando derecho y la cancha en medio, aunque caiga
//   sobre el pliegue (Héctor lo prefiere así a partir la cancha).
// Cada juego elige sus mandos (`ConsolaMandos.Tipo`): palanca + botones, dos palancas,
// un área grande para deslizar, o nada (toda la pantalla se toca).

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
    enum Tipo: Equatable {
        /// Palanca a la izquierda y botones a la derecha (naves, bloques).
        case palanca
        /// Una palanca de cada lado y sin botones: se juega con la mano que quieras (laberinto, serpiente).
        case dosPalancas
        /// Juegos que solo van de lado: un área grande para deslizar y tocar (paletas, carritos).
        case deslizar(String)
        /// Juegos de un solo botón: sin controles, toda la pantalla se toca.
        case todoToca
    }

    var tipo: Tipo = .palanca
    var color: Color = .white
    /// La palanca también da diagonales (arriba + izquierda a la vez). Solo para juegos donde
    /// dos direcciones juntas tienen sentido; en laberintos y bloques estorba.
    var diagonales = false
    /// Solo con `.palanca`: de 0 a 2 botones; el primero es el principal (A, a la derecha y más arriba).
    var botones: [ConsolaBoton] = []
}

/// Dónde va cada cosa en la consola.
struct ConsolaPlan: Equatable {
    enum Forma: Equatable {
        /// De pie: pantalla arriba y controles abajo.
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
    /// `sinControles`: juegos donde toda la pantalla se toca; la cancha se queda con el lugar de los controles.
    init(size: CGSize, fold: CGRect?, aspect: CGFloat = 2.0 / 3.0, salir: CGFloat = Self.exitButtonSpace, sinControles: Bool = false) {
        guard size.width > 0, size.height > 0 else { return }
        let r = CGRect(origin: .zero, size: size)
        let gap: CGFloat = 10

        // El Duo como laptop: la pantalla en la mitad de arriba y los controles en la de abajo.
        // Sin controles no hay nada que bajar: la cancha ocupa todo, también sobre el pliegue.
        if !sinControles, let fold, fold.intersects(r), !fold.isVerticalFold {
            let controles = CGRect(x: gap, y: fold.maxY + gap, width: size.width - gap * 2, height: max(0, size.height - fold.maxY - gap * 2))
            bolsillo(size: size, alto: max(0, fold.minY), controles: controles, salir: salir)
            return
        }

        if size.height >= size.width * 1.05 {
            if sinControles {
                bolsillo(size: size, alto: size.height - gap, controles: .zero, salir: salir)
            } else {
                let alto = min(max(size.height * 0.34, 170), 330, size.height * 0.45)
                let controles = CGRect(x: gap, y: size.height - alto, width: size.width - gap * 2, height: alto - gap)
                bolsillo(size: size, alto: controles.minY - gap, controles: controles, salir: salir)
            }
        } else {
            mandos(size: size, aspect: aspect, salir: salir)
            if sinControles {
                // La cancha se queda también con el lugar del mando izquierdo; el marcador sigue a la derecha.
                field = CGRect(x: gap, y: field.minY, width: max(0, field.maxX - gap), height: field.height)
                marcoPantalla = field
                pad = .zero
                botones = .zero
                mandoIzquierdo = .zero
                mandoDerecho = .zero
            }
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
        // Palanca a la izquierda (zona cuadrada) y botones a la derecha, como en la consola.
        let lado = min(controles.width * 0.5, controles.height)
        pad = CGRect(x: controles.minX, y: controles.minY, width: lado, height: controles.height)
        botones = CGRect(x: pad.maxX, y: controles.minY, width: max(0, controles.maxX - pad.maxX), height: controles.height)
    }

    /// Un mando a cada lado: palanca a la izquierda; marcador y botones a la derecha.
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

    /// Toda la franja de controles de pie (palanca + botones), para el área de deslizar.
    var controles: CGRect { pad.union(botones) }

    /// Las dos zonas donde va una palanca de cada lado: media franja de pie, un mando cada una acostado.
    var zonasDePalancas: (CGRect, CGRect) {
        // Acostado el marcador ocupa lo alto del mando derecho: la izquierda baja igual, para que
        // las dos palancas queden a la misma altura.
        guard forma == .bolsillo else {
            return (CGRect(x: pad.minX, y: botones.minY, width: pad.width, height: botones.height), botones)
        }
        let franja = controles
        let mitad = franja.width / 2
        return (CGRect(x: franja.minX, y: franja.minY, width: mitad, height: franja.height),
                CGRect(x: franja.minX + mitad, y: franja.minY, width: mitad, height: franja.height))
    }

    /// Diámetro de cada botón para cuántos son.
    func tamanoBoton(cuantos: Int) -> CGFloat {
        let lado = min(botones.width, botones.height)
        return cuantos > 1 ? min(lado * 0.42, 104) : min(lado * 0.56, 124)
    }
}

// MARK: - Palanca

/// Palanca que se arrastra. Aparece donde pones el dedo dentro de su zona y avisa hacia dónde
/// la empujas (arriba, abajo, izquierda o derecha); puedes rodar de una dirección a otra sin soltar.
struct ConsolaPalanca: View {
    var color: Color = .white
    var diagonales = false
    let alApretar: (SoloArcadeButton) -> Void
    let alSoltar: (SoloArcadeButton) -> Void

    @State private var apretados: Set<SoloArcadeButton> = []
    /// Dónde quedó la base al poner el dedo y cuánto se ha empujado la bola.
    @State private var base: CGPoint?
    @State private var empuje: CGSize = .zero
    @GestureState private var tocando = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let radio = ConsolaPalanca.radio(en: size)
            let centro = base ?? CGPoint(x: size.width / 2, y: size.height / 2)
            ZStack {
                ZStack {
                    ConsolaCirculoPixel(celdas: 16).fill(color.opacity(base == nil ? 0.6 : 1))
                    ConsolaCirculoPixel(celdas: 16).fill(Color(hex: 0x15172A)).padding(max(5, radio * 0.15))
                }
                .frame(width: radio * 2, height: radio * 2)
                .position(centro)
                ConsolaCirculoPixel(celdas: 10).fill(color)
                    .frame(width: radio * 0.95, height: radio * 0.95)
                    .position(x: centro.x + empuje.width, y: centro.y + empuje.height)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($tocando) { _, t, _ in t = true }
                    .onChanged { value in mueve(value, size: size, radio: radio) }
                    .onEnded { _ in suelta() }
            )
        }
        .onChange(of: tocando) { _, t in if !t { suelta() } }
        .onDisappear(perform: suelta)
        .accessibilityElement()
        .accessibilityLabel("Palanca")
        .accessibilityAction(named: "Arriba") { toque(.up) }
        .accessibilityAction(named: "Abajo") { toque(.down) }
        .accessibilityAction(named: "Izquierda") { toque(.left) }
        .accessibilityAction(named: "Derecha") { toque(.right) }
    }

    static func radio(en size: CGSize) -> CGFloat {
        max(0, min(min(size.width, size.height) * 0.34, 84))
    }

    /// Direcciones de un empuje; cerca del centro no hay ninguna.
    /// - Sin diagonales gana el eje más empujado. Para cambiar de eje hay que pasarse un poco
    ///   (`antes` es lo que ya estaba apretado), así no tiembla al ir justo en diagonal.
    /// - Con diagonales, entre dos ejes se aprietan los dos.
    static func direcciones(_ empuje: CGSize, radio: CGFloat, diagonales: Bool = false,
                            antes: Set<SoloArcadeButton> = []) -> Set<SoloArcadeButton> {
        let dx = empuje.width
        let dy = empuje.height
        guard radio > 0, hypot(dx, dy) >= radio * 0.28 else { return [] }
        let horizontal: SoloArcadeButton = dx > 0 ? .right : .left
        let vertical: SoloArcadeButton = dy > 0 ? .down : .up
        if diagonales {
            // Ocho rumbos de 45°: un eje cuenta si no está a menos de 22.5° del otro.
            var juntos: Set<SoloArcadeButton> = []
            if abs(dx) > abs(dy) * 0.414 { juntos.insert(horizontal) }
            if abs(dy) > abs(dx) * 0.414 { juntos.insert(vertical) }
            return juntos
        }
        let ibaDeLado = antes.contains(.left) || antes.contains(.right)
        let ibaDeFrente = antes.contains(.up) || antes.contains(.down)
        let ventaja: CGFloat = 1.25
        if ibaDeLado { return abs(dy) > abs(dx) * ventaja ? [vertical] : [horizontal] }
        if ibaDeFrente { return abs(dx) > abs(dy) * ventaja ? [horizontal] : [vertical] }
        return abs(dx) > abs(dy) ? [horizontal] : [vertical]
    }

    private func toque(_ boton: SoloArcadeButton) {
        alApretar(boton)
        alSoltar(boton)
    }

    private func mueve(_ value: DragGesture.Value, size: CGSize, radio: CGFloat) {
        // La base se planta donde cae el dedo, sin salirse de su zona.
        let origen = base ?? CGPoint(
            x: min(max(value.startLocation.x, radio), max(radio, size.width - radio)),
            y: min(max(value.startLocation.y, radio), max(radio, size.height - radio))
        )
        if base == nil { base = origen }
        var dx = value.location.x - origen.x
        var dy = value.location.y - origen.y
        let largo = hypot(dx, dy)
        if largo > radio, largo > 0 {
            dx *= radio / largo
            dy *= radio / largo
        }
        empuje = CGSize(width: dx, height: dy)
        cambia(a: ConsolaPalanca.direcciones(empuje, radio: radio, diagonales: diagonales, antes: apretados))
    }

    private func suelta() {
        base = nil
        empuje = .zero
        cambia(a: [])
    }

    private func cambia(a nuevos: Set<SoloArcadeButton>) {
        guard nuevos != apretados else { return }
        let sueltos = apretados.subtracting(nuevos)
        let entran = nuevos.subtracting(apretados)
        apretados = nuevos
        sueltos.forEach(alSoltar)
        if !entran.isEmpty { Haptics.tap() }
        entran.forEach(alApretar)
    }
}

// MARK: - Área de deslizar

/// Área grande para juegos que solo van de lado: desliza para mover y toca para la acción.
struct ConsolaDeslizador: View {
    let texto: String
    var color: Color = .white
    /// Desplazamiento como fracción del ancho de la cancha.
    let alDeslizar: (CGFloat) -> Void
    /// Toque corto; `x` va de 0 (izquierda) a 1 (derecha) dentro del área.
    let alTocar: (CGFloat) -> Void
    /// Al poner el dedo, antes de saber si desliza o toca (para juegos que reaccionan al instante).
    var alBajar: (CGFloat) -> Void = { _ in }
    /// Qué parte del ancho total representa esta área: con una de cada lado (acostado), la de la
    /// izquierda avisa de 0 a 0.5 y la de la derecha de 0.5 a 1.
    var tramo: ClosedRange<CGFloat> = 0...1

    @State private var ultimaX: CGFloat?
    @State private var recorrido: CGFloat = 0
    /// Vuelve solo a `false` si el sistema cancela el toque (pausa, aviso…).
    @GestureState private var tocando = false

    private func lugar(_ x: CGFloat, ancho: CGFloat) -> CGFloat {
        let dentro = min(1, max(0, x / ancho))
        return tramo.lowerBound + dentro * (tramo.upperBound - tramo.lowerBound)
    }

    var body: some View {
        GeometryReader { proxy in
            let ancho = proxy.size.width
            Rectangle()
                .fill(Color(hex: 0x15172A))
                .overlay(Rectangle().strokeBorder(color, style: StrokeStyle(lineWidth: 3, dash: [9, 6])))
                .overlay {
                    VStack(spacing: 8) {
                        ArcadeSymbol(systemName: "arrow.left.and.right")
                            .font(.system(size: 26, weight: .heavy))
                        Text(texto.uppercased())
                            .font(Arcade.font(ancho > 240 ? 15 : 11))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(color)
                    .padding(8)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($tocando) { _, t, _ in t = true }
                        .onChanged { value in
                            if ultimaX == nil, ancho > 0 { alBajar(lugar(value.location.x, ancho: ancho)) }
                            if let ultimaX {
                                let dx = value.location.x - ultimaX
                                recorrido += abs(dx)
                                // Mismo recorrido del dedo, mismo movimiento, sea el área ancha o angosta.
                                alDeslizar(dx / max(ancho, 320))
                            }
                            ultimaX = value.location.x
                        }
                        .onEnded { value in
                            if recorrido < 10, ancho > 0 { alTocar(lugar(value.location.x, ancho: ancho)) }
                            ultimaX = nil
                            recorrido = 0
                        }
                )
        }
        .onChange(of: tocando) { _, t in
            // Toque cancelado: el siguiente arrastre empieza de cero, sin brinco.
            if !t {
                ultimaX = nil
                recorrido = 0
            }
        }
        .accessibilityElement()
        .accessibilityLabel(texto)
        .accessibilityAddTraits(.allowsDirectInteraction)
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
