import SwiftUI

/// Aleteo Neón: un murciélago de píxeles cruza una ciudad de noche entre torres de neón.
/// Un toque en cualquier parte de la pantalla lo hace aletear hacia arriba; la gravedad lo baja.
///
/// Coordenadas lógicas: el alto siempre mide `alto` (600) y el ancho depende de la pantalla
/// (de pie se ve menos camino, acostado se ve más). `x` crece a la derecha y `y` hacia abajo.
@MainActor
final class AleteoEngine {
    // MARK: Reglas (las pruebas y el texto de reglas las leen)

    nonisolated static let alto: Double = 600
    /// Donde empieza el piso.
    nonisolated static let suelo: Double = 552
    nonisolated static let gravedad: Double = 1500
    /// Velocidad hacia arriba de cada aleteo.
    nonisolated static let impulso: Double = -440
    nonisolated static let caidaMaxima: Double = 720
    nonisolated static let radio: Double = 12
    nonisolated static let anchoTorre: Double = 66
    nonisolated static let separacion: Double = 250
    nonisolated static let puntosGema = 3
    /// Desde cuántas torres algunas empiezan a subir y bajar.
    nonisolated static let torresMovilesDesde = 15

    enum Fase: Equatable {
        /// Flotando, esperando el primer toque.
        case listo
        case volando
        /// Chocó: cae hasta el piso.
        case cayendo
        case fin
    }

    struct Torre: Equatable {
        var x: Double
        /// Centro del hueco por donde se pasa.
        var centro: Double
        var hueco: Double
        var color: Color
        /// Centro original y vaivén (torres que suben y bajan).
        var base: Double
        var amplitud: Double = 0
        var desfase: Double = 0
        var contada = false

        var arriba: Double { centro - hueco / 2 }
        var abajo: Double { centro + hueco / 2 }
        var izquierda: Double { x - AleteoEngine.anchoTorre / 2 }
        var derecha: Double { x + AleteoEngine.anchoTorre / 2 }
    }

    struct Gema: Equatable {
        var x: Double
        var y: Double
        var tomada = false
    }

    struct Letrero {
        var texto: String
        var x: Double, y: Double
        var nace: Double
        var color: Color
        var tamano: CGFloat = 16
    }

    let fx = Chispas()
    let color: Color

    private(set) var ancho: Double = 360
    private(set) var fase: Fase = .listo
    private(set) var y: Double = 270
    private(set) var vel: Double = 0
    private(set) var torres: [Torre] = []
    private(set) var gemas: [Gema] = []
    private(set) var letreros: [Letrero] = []
    private(set) var score = 0
    private(set) var cruzadas = 0
    private(set) var gemasTomadas = 0
    private(set) var tiempo: Double = 0
    /// Distancia avanzada (mueve el piso y la ciudad del fondo).
    private(set) var recorrido: Double = 0
    private var aleteoEn: Double = -1
    private var choqueEn: Double = 0
    private var rng: SoloArcadeRandom

    static let colores: [Color] = [Arcade.cyan, Arcade.magenta, Arcade.green, Arcade.orange, Arcade.blue]

    init(color: Color, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.color = color
        rng = SoloArcadeRandom(seed: seed)
    }

    var isOver: Bool { fase == .fin }

    /// El murciélago se queda en una columna fija; lo que se mueve es la ciudad.
    var jugadorX: Double { max(100, min(ancho * 0.28, 260)) }

    /// Velocidad del camino: sube con cada torre cruzada.
    var velocidad: Double { min(270, 150 + Double(cruzadas) * 3.2) }

    /// Alto del hueco: se cierra poco a poco hasta un mínimo.
    var hueco: Double { max(140, 196 - Double(cruzadas) * 1.4) }

    /// Ajusta el ancho visible (en unidades lógicas) al tamaño de la pantalla.
    func ajusta(ancho nuevo: Double) {
        ancho = max(200, nuevo)
    }

    // MARK: Controles

    /// Un toque en cualquier parte de la pantalla.
    func toque() {
        switch fase {
        case .listo:
            fase = .volando
            Sonido.play(.empezar)
            aletea()
            agregaTorres()
        case .volando:
            aletea()
        case .cayendo, .fin:
            break
        }
    }

    private func aletea() {
        vel = Self.impulso
        aleteoEn = tiempo
        Haptics.tap()
        Sonido.play(.giro, notas: 2, volumen: 0.7)
        fx.estallido(en: CGPoint(x: jugadorX - 6, y: y + 10), color: color, cantidad: 5, velocidad: 70, lado: 3,
                     vida: 0.3, gravedad: 120, direccion: .pi * 0.75, apertura: .pi / 2)
    }

    // MARK: Simulación

    func update(dt: Double) {
        tiempo += dt
        letreros.removeAll { tiempo - $0.nace > 1.2 }
        switch fase {
        case .listo:
            y = 270 + sin(tiempo * 3) * 10
            recorrido += 60 * dt
            if tiempo - aleteoEn > 0.32 { aleteoEn = tiempo }
        case .volando:
            cae(dt)
            if y < Self.radio {
                y = Self.radio
                vel = max(0, vel)
            }
            avanza(dt)
            revisa()
        case .cayendo:
            cae(dt)
            if y + Self.radio >= Self.suelo {
                y = Self.suelo - Self.radio
                vel = 0
            }
            if tiempo - choqueEn > 1.0 { fase = .fin }
        case .fin:
            break
        }
    }

    private func cae(_ dt: Double) {
        vel = min(Self.caidaMaxima, vel + Self.gravedad * dt)
        y += vel * dt
    }

    private func avanza(_ dt: Double) {
        let paso = velocidad * dt
        recorrido += paso
        for i in torres.indices {
            torres[i].x -= paso
            if torres[i].amplitud > 0 {
                torres[i].centro = torres[i].base + sin(tiempo * 1.6 + torres[i].desfase) * torres[i].amplitud
            }
        }
        for i in gemas.indices { gemas[i].x -= paso }
        torres.removeAll { $0.derecha < -40 }
        gemas.removeAll { $0.x < -40 || $0.tomada }
        agregaTorres()
    }

    /// Puntos, gemas y choques.
    private func revisa() {
        let px = jugadorX
        for i in torres.indices where !torres[i].contada && torres[i].derecha < px - Self.radio {
            torres[i].contada = true
            cruzadas += 1
            score += 1
            if cruzadas.isMultiple(of: 10) {
                Sonido.play(.nivel)
                Haptics.success()
                fx.onda(en: CGPoint(x: px, y: y), color: Arcade.yellow, radio: 60)
                letreros.append(Letrero(texto: "¡\(cruzadas) TORRES!", x: ancho / 2, y: 200, nace: tiempo, color: Arcade.yellow, tamano: 26))
            } else {
                Sonido.play(.toque, notas: 5, volumen: 0.6)
            }
        }
        for i in gemas.indices where !gemas[i].tomada && hypot(gemas[i].x - px, gemas[i].y - y) < Self.radio + 12 {
            gemas[i].tomada = true
            gemasTomadas += 1
            score += Self.puntosGema
            Haptics.hit()
            Sonido.play(.moneda)
            fx.estallido(en: CGPoint(x: gemas[i].x, y: gemas[i].y), color: Arcade.yellow, cantidad: 14, velocidad: 170, vida: 0.45)
            letreros.append(Letrero(texto: "+\(Self.puntosGema)", x: gemas[i].x, y: gemas[i].y - 20, nace: tiempo, color: Arcade.yellow))
        }
        if y + Self.radio >= Self.suelo {
            y = Self.suelo - Self.radio
            choca()
            return
        }
        if torres.contains(where: { tocaTorre($0, x: px, y: y) }) { choca() }
    }

    /// Choque entre el círculo del murciélago y los dos postes de una torre.
    nonisolated static func toca(_ torre: Torre, x: Double, y: Double) -> Bool {
        func dentro(_ top: Double, _ bottom: Double) -> Bool {
            guard bottom > top else { return false }
            let cx = min(max(x, torre.izquierda), torre.derecha)
            let cy = min(max(y, top), bottom)
            return hypot(x - cx, y - cy) < radio
        }
        return dentro(-200, torre.arriba) || dentro(torre.abajo, suelo)
    }

    private func tocaTorre(_ torre: Torre, x: Double, y: Double) -> Bool { Self.toca(torre, x: x, y: y) }

    private func choca() {
        guard fase == .volando else { return }
        fase = .cayendo
        choqueEn = tiempo
        vel = min(vel, -160)
        Haptics.thud()
        Haptics.error()
        Sonido.play(.choque)
        Impacto.golpe(.medio, color: Arcade.red)
        fx.estallido(en: CGPoint(x: jugadorX, y: y), color: color, cantidad: 26, velocidad: 230, lado: 5, vida: 0.7, gravedad: 320)
        fx.onda(en: CGPoint(x: jugadorX, y: y), color: Arcade.red, radio: 50)
    }

    /// Mantiene la fila de torres un poco más allá del borde derecho.
    private func agregaTorres() {
        guard fase == .volando else { return }
        while (torres.last?.x ?? -.infinity) < ancho + 60 {
            let x = torres.last.map { $0.x + Self.separacion } ?? (ancho + 120)
            let h = hueco
            let margen = h / 2 + 50
            var centro = Double.random(in: margen...(Self.suelo - margen), using: &rng)
            if let previo = torres.last?.centro {
                // Nunca un salto imposible de una torre a la siguiente.
                centro = min(max(centro, previo - 220), previo + 220)
            }
            var torre = Torre(x: x, centro: centro, hueco: h,
                              color: Self.colores.randomElement(using: &rng)!, base: centro)
            if cruzadas + torres.count >= Self.torresMovilesDesde, Int.random(in: 0..<3, using: &rng) == 0 {
                let libre = min(centro - margen, Self.suelo - margen - centro)
                torre.amplitud = min(55, max(0, libre))
                torre.desfase = Double.random(in: 0..<(2 * .pi), using: &rng)
            }
            if let previa = torres.last, Int.random(in: 0..<3, using: &rng) == 0 {
                // Gema entre dos torres: cerca del camino, pero hay que ir por ella.
                let medio = (previa.base + torre.base) / 2 + Double.random(in: -70...70, using: &rng)
                gemas.append(Gema(x: (previa.x + x) / 2, y: min(max(medio, 60), Self.suelo - 50)))
            }
            torres.append(torre)
        }
    }

    // MARK: Para pruebas

    /// Pone al murciélago en una altura dada (pruebas).
    func coloca(y nueva: Double, vel nuevaVel: Double = 0) {
        y = nueva
        vel = nuevaVel
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext) {
        let w = CGFloat(ancho)
        let suelo = CGFloat(Self.suelo)
        ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: CGFloat(Self.alto))), with: .color(.black))
        SoloArcadeDraw.starfield(ctx, size: CGSize(width: w, height: suelo - 120), count: max(30, Int(w / 9)), seed: 108, time: tiempo)
        dibujaCiudad(ctx, ancho: w, suelo: suelo)
        for gema in gemas where !gema.tomada { dibujaGema(ctx, gema) }
        for torre in torres { dibujaTorre(ctx, torre, suelo: suelo) }
        dibujaPiso(ctx, ancho: w, suelo: suelo)
        dibujaMurcielago(ctx)
    }

    /// Edificios del fondo que avanzan más lento que las torres.
    private func dibujaCiudad(_ ctx: GraphicsContext, ancho w: CGFloat, suelo: CGFloat) {
        let paso: CGFloat = 54
        let corrimiento = CGFloat(recorrido * 0.25).truncatingRemainder(dividingBy: paso)
        let primero = Int((recorrido * 0.25) / Double(paso))
        var i = 0
        var x = -corrimiento
        while x < w + paso {
            let n = primero + i
            let alto = CGFloat(50 + (n * 37 % 7) * 16)
            let anchoEdificio = paso - CGFloat(n * 13 % 3) * 6
            let rect = CGRect(x: x, y: suelo - alto, width: anchoEdificio, height: alto)
            ctx.fill(Path(rect), with: .color(Arcade.darkBlue))
            ctx.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 3)), with: .color(Arcade.blue))
            // Ventanas encendidas (fijas por edificio para que no parpadeen).
            var fila: CGFloat = rect.minY + 12
            var k = n
            while fila < suelo - 10 {
                var col = rect.minX + 8
                while col < rect.maxX - 8 {
                    k = (k &* 1103 &+ 12345) & 0x7FFF
                    if k % 5 == 0 {
                        ctx.fill(Path(CGRect(x: col, y: fila, width: 6, height: 6)), with: .color(Arcade.yellow.opacity(0.7)))
                    }
                    col += 14
                }
                fila += 16
            }
            x += paso
            i += 1
        }
    }

    private func dibujaTorre(_ ctx: GraphicsContext, _ t: Torre, suelo: CGFloat) {
        let ancho = CGFloat(Self.anchoTorre)
        let x = CGFloat(t.izquierda)
        let tapa: CGFloat = 22
        func poste(_ top: CGFloat, _ bottom: CGFloat, tapaArriba: Bool) {
            guard bottom > top else { return }
            let cuerpo = CGRect(x: x + 4, y: top, width: ancho - 8, height: bottom - top)
            ctx.fill(Path(cuerpo), with: .color(.black))
            ctx.stroke(Path(cuerpo), with: .color(t.color), lineWidth: 4)
            // Rayas de neón por dentro.
            ctx.fill(Path(CGRect(x: cuerpo.minX + 12, y: top, width: 4, height: cuerpo.height)), with: .color(t.color.opacity(0.45)))
            ctx.fill(Path(CGRect(x: cuerpo.maxX - 18, y: top, width: 4, height: cuerpo.height)), with: .color(t.color.opacity(0.25)))
            let tapaY = tapaArriba ? top : bottom - tapa
            let r = CGRect(x: x - 2, y: tapaY, width: ancho + 4, height: tapa)
            ctx.fill(Path(r), with: .color(t.color))
            ctx.fill(Path(CGRect(x: r.minX + 6, y: r.minY + 6, width: r.width - 12, height: 4)), with: .color(.white.opacity(0.8)))
        }
        poste(-10, CGFloat(t.arriba), tapaArriba: false)
        poste(CGFloat(t.abajo), suelo, tapaArriba: true)
    }

    private func dibujaGema(_ ctx: GraphicsContext, _ g: Gema) {
        let brillo = Int(tiempo * 6).isMultiple(of: 2)
        let r: CGFloat = brillo ? 11 : 9
        let c = CGPoint(x: g.x, y: g.y)
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addLine(to: CGPoint(x: c.x + r, y: c.y))
        p.addLine(to: CGPoint(x: c.x, y: c.y + r))
        p.addLine(to: CGPoint(x: c.x - r, y: c.y))
        p.closeSubpath()
        ctx.fill(p, with: .color(Arcade.yellow))
        ctx.fill(Path(CGRect(x: c.x - 3, y: c.y - 5, width: 4, height: 4)), with: .color(.white))
    }

    private func dibujaPiso(_ ctx: GraphicsContext, ancho w: CGFloat, suelo: CGFloat) {
        let piso = CGRect(x: 0, y: suelo, width: w, height: CGFloat(Self.alto) - suelo)
        ctx.fill(Path(piso), with: .color(.black))
        ctx.fill(Path(CGRect(x: 0, y: suelo, width: w, height: 5)), with: .color(Arcade.magenta))
        let paso: CGFloat = 30
        var x = -CGFloat(recorrido).truncatingRemainder(dividingBy: paso)
        while x < w {
            var raya = Path()
            raya.move(to: CGPoint(x: x, y: suelo + 10))
            raya.addLine(to: CGPoint(x: x + 14, y: suelo + 10))
            raya.addLine(to: CGPoint(x: x + 4, y: piso.maxY))
            raya.addLine(to: CGPoint(x: x - 10, y: piso.maxY))
            raya.closeSubpath()
            ctx.fill(raya, with: .color(Arcade.darkGray))
            x += paso
        }
    }

    // Murciélago de 15 x 9 píxeles. `P` el color del jugador, `W` blanco, `K` negro.
    static let alasArriba = [
        "P.............P",
        "PP...........PP",
        "PPP..P...P..PPP",
        ".PPP.PPPPP.PPP.",
        "..PPPPWPWPPPP..",
        "...PPPKPKPPP...",
        "......PPP......",
        ".......P.......",
        "...............",
    ]
    static let alasAbajo = [
        "...............",
        ".....P...P.....",
        ".....PPPPP.....",
        "....PPWPWPP....",
        "..PPPPKPKPPPP..",
        ".PPPPPPPPPPPPP.",
        "PPP...PPP...PPP",
        "PP.....P.....PP",
        "P.............P",
    ]

    private func dibujaMurcielago(_ ctx: GraphicsContext) {
        let arriba = tiempo - aleteoEn < 0.14 && fase != .cayendo && fase != .fin
        let filas = arriba ? Self.alasArriba : Self.alasAbajo
        var c = ctx
        c.translateBy(x: jugadorX, y: y)
        let giro: Double = switch fase {
        case .listo: 0
        case .volando: min(0.9, max(-0.4, vel / 800))
        case .cayendo, .fin: 1.3
        }
        c.rotate(by: .radians(giro))
        let px: CGFloat = 3
        for (fila, texto) in filas.enumerated() {
            for (col, letra) in texto.enumerated() where letra != "." {
                let tinta: Color = letra == "W" ? .white : letra == "K" ? .black : color
                c.fill(Path(CGRect(x: (CGFloat(col) - 7.5) * px, y: (CGFloat(fila) - 4.5) * px, width: px, height: px)), with: .color(tinta))
            }
        }
    }

    func drawText(_ ctx: GraphicsContext) {
        let w = ancho
        if fase == .listo {
            ctx.arcadeText("ALETEO NEÓN", size: 34, color: Arcade.cyan, at: CGPoint(x: w / 2, y: 150))
            if Int(tiempo * 2.5).isMultiple(of: 2) {
                ctx.arcadeText("TOCA PARA VOLAR", size: 18, at: CGPoint(x: w / 2, y: 380))
            }
            ctx.arcadeText("en cualquier parte", size: 12, color: Arcade.gray, at: CGPoint(x: w / 2, y: 410))
        }
        for l in letreros {
            let edad = tiempo - l.nace
            guard edad >= 0 else { continue }
            ctx.arcadeText(l.texto, size: l.tamano, color: l.color.opacity(max(0, 1 - edad / 1.2)),
                           at: CGPoint(x: l.x, y: l.y - edad * 40))
        }
    }
}
