import SwiftUI

/// Ritmo Cubo: un cubo corre solo hacia la derecha y tú solo tocas para saltar.
/// Picos, bloques, trampolines y esferas; tres niveles con banderas para revivir.
@MainActor
final class RitmoCuboEngine: SoloArcadeEngine {
    // MARK: Reglas (las pruebas y el texto de reglas las leen)

    nonisolated static let vidasIniciales = 5
    nonisolated static let vidasMaximas = 5
    nonisolated static let puntosEstrella = 10
    nonisolated static let puntosNivel = 50
    nonisolated static let puntosSinChocar = 50
    /// Cada vuelta a los niveles va un poco más rápido, hasta este tope.
    nonisolated static let velocidadMaxima = 1.12
    nonisolated static let presentacion = 1.4
    nonisolated static let pausaChoque = 1.0
    nonisolated static let pausaNivel = 2.2

    enum Fase: Equatable {
        /// Letrero del nivel antes de arrancar.
        case presentando
        case corriendo
        case chocando
        case nivelSuperado
        case fin
    }

    struct Letrero {
        var texto: String
        var x: Double, y: Double
        var nace: Double
        var color: Color
    }

    // MARK: Cancha (unidades lógicas)

    /// Siempre 480 de ancho; de pie la cancha crece hacia arriba (más cielo) para llenar la pantalla.
    var fieldSize: CGSize { CGSize(width: Self.ancho, height: altoCancha) }
    private(set) var altoCancha: CGFloat = RitmoCuboEngine.altoMinimo
    static let ancho: CGFloat = 480
    static let altoMinimo: CGFloat = 360
    static let altoMaximo: CGFloat = 780
    /// Puntos por casilla.
    static let casilla: CGFloat = 30
    /// Altura del piso en la cancha: deja 60 de suelo abajo.
    var piso: CGFloat { altoCancha - 60 }

    /// Alto de la cancha para que llene un espacio de este tamaño (en múltiplos de una casilla).
    static func alto(para espacio: CGSize) -> CGFloat {
        guard espacio.width > 0, espacio.height > 0 else { return altoMinimo }
        let alto = ancho * espacio.height / espacio.width
        return min(altoMaximo, max(altoMinimo, (alto / casilla).rounded(.down) * casilla))
    }

    func ajusta(alto: CGFloat) {
        altoCancha = min(Self.altoMaximo, max(Self.altoMinimo, alto))
    }
    /// Casillas que se ven detrás del cubo.
    static let detras: Double = 4

    let fx = Chispas()
    let colorJugador: Color

    private(set) var score = 0
    private(set) var isOver = false
    private(set) var fase: Fase = .presentando
    private(set) var indiceNivel = 0
    private(set) var vuelta = 1
    private(set) var vidas = RitmoCuboEngine.vidasIniciales
    private(set) var intentos = 1
    /// Intento dentro del nivel actual (1 = la primera vez).
    private(set) var intentoNivel = 1
    private(set) var fisica = RitmoCuboFisica()
    private(set) var tiempo: Double = 0
    private(set) var desdeFase: Double = 0
    /// Columna más lejana a la que llegaste en este nivel (los puntos de avance solo se cuentan una vez).
    private(set) var mejorColumna = 0
    /// Bandera donde se revive (columna).
    private(set) var bandera = 0
    private(set) var estrellasTomadas: Set<Int> = []
    private(set) var chocoEnNivel = false
    private(set) var giro: Double = 0
    private(set) var estela: [CGPoint] = []
    private(set) var letreros: [Letrero] = []
    private(set) var sosteniendo = false
    /// Para que el primer nivel muestre cómo se juega hasta el primer salto.
    private(set) var yaSalto = false

    private var acumulado: Double = 0
    private var toques = 0
    private var campoTocando = false
    private var ultimaEstela: Double = 0

    init(colorJugador: Color) {
        self.colorJugador = colorJugador
    }

    var nivel: RitmoCuboNivel { RitmoCuboNivel.todos[indiceNivel] }

    var velocidad: Double {
        min(Self.velocidadMaxima, nivel.velocidad + 0.06 * Double(vuelta - 1))
    }

    /// Avance del nivel de 0 a 1.
    var avance: Double {
        min(1, max(0, fisica.x / Double(max(1, nivel.largo - RitmoCuboNivel.final))))
    }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Nivel", value: vuelta > 1 ? "\(nivel.numero)·V\(vuelta)" : "\(nivel.numero)"),
            SoloArcadeHUDItem(title: "Vidas", value: "\(vidas)", symbol: "heart.fill"),
            SoloArcadeHUDItem(title: "Avance", value: "\(Int(avance * 100))%"),
        ]
    }

    // MARK: Controles
    //
    // Con `ConsolaMandos(tipo: .todoToca)` el toque fuera de la cancha llega como `.action` y dentro como `fieldAim`.
    // Se cuentan los dedos para que dos toques encimados no se pisen.

    func press(_ button: SoloArcadeButton) {
        guard button == .action || button == .up else { return }
        toques += 1
        guard toques == 1 else { return }
        sosteniendo = true
        fisica.aprieta()
    }

    func release(_ button: SoloArcadeButton) {
        guard button == .action || button == .up else { return }
        toques = max(0, toques - 1)
        guard toques == 0 else { return }
        sosteniendo = false
        fisica.suelta()
    }

    /// Dentro de la cancha el toque llega por aquí; fuera de ella, como `.action`.
    var aimsWithTouch: Bool { true }

    func fieldAim(x: CGFloat, touching: Bool) {
        guard touching != campoTocando else { return }
        campoTocando = touching
        if touching { press(.action) } else { release(.action) }
    }

    // MARK: Simulación

    func update(dt: Double) {
        guard !isOver else { return }
        tiempo += dt
        letreros.removeAll { tiempo - $0.nace > 1.0 }
        switch fase {
        case .presentando:
            if tiempo - desdeFase >= Self.presentacion { cambia(a: .corriendo) }
        case .corriendo:
            acumulado += dt
            while acumulado >= RitmoCuboFisica.paso && fase == .corriendo {
                acumulado -= RitmoCuboFisica.paso
                pasoFijo()
            }
            animaCubo(dt)
        case .chocando:
            if tiempo - desdeFase >= Self.pausaChoque { revive() }
        case .nivelSuperado:
            if tiempo - desdeFase >= Self.pausaNivel { siguienteNivel() }
        case .fin:
            break
        }
    }

    private func cambia(a nueva: Fase) {
        fase = nueva
        desdeFase = tiempo
        acumulado = 0
    }

    private func pasoFijo() {
        let eventos = fisica.avanza(en: nivel, sosteniendo: sosteniendo, velocidad: velocidad)
        for evento in eventos { atiende(evento) }
        guard fase == .corriendo else { return }

        let columna = Int(fisica.x)
        if columna > mejorColumna {
            score += columna - mejorColumna
            mejorColumna = columna
        }
        if let nueva = nivel.banderas.last(where: { $0 <= columna }), nueva > bandera {
            bandera = nueva
            Haptics.selection()
            Sonido.play(.bandera)
            fx.onda(en: punto(x: Double(nueva) + 0.5, y: 2), color: Arcade.green, radio: 60)
            letreros.append(Letrero(texto: "¡BANDERA!", x: Double(nueva), y: 4.2, nace: tiempo, color: Arcade.green))
        }
        if fisica.x >= Double(nivel.largo - RitmoCuboNivel.final) { supera() }
    }

    private func atiende(_ evento: RitmoCuboFisica.Evento) {
        let centro = punto(x: fisica.x + 0.5, y: fisica.y + 0.5)
        let pies = punto(x: fisica.x + 0.5, y: fisica.y)
        switch evento {
        case .salto:
            yaSalto = true
            Haptics.tap()
            Sonido.play(.salto, notas: 2, volumen: 0.7)
            fx.estallido(en: pies, color: nivel.color, cantidad: 6, velocidad: 90, lado: 4, vida: 0.3, gravedad: 200, direccion: .pi, apertura: .pi / 2)
        case .aterriza:
            fx.estallido(en: pies, color: .white, cantidad: 4, velocidad: 60, lado: 3, vida: 0.25, direccion: .pi, apertura: .pi / 3)
        case .trampolin:
            Haptics.hit()
            Sonido.play(.rebote, notas: 7)
            fx.onda(en: pies, color: Arcade.yellow, radio: 36)
            fx.estallido(en: pies, color: Arcade.yellow, cantidad: 10, velocidad: 160, vida: 0.4, direccion: -.pi / 2, apertura: .pi / 2)
        case .esfera(let i):
            yaSalto = true
            Haptics.hit()
            Sonido.play(.giro, notas: 5)
            let o = nivel.objetos[i]
            fx.onda(en: punto(x: Double(o.x) + 0.5, y: Double(o.y) + 0.5), color: Arcade.yellow, radio: 44)
        case .estrella(let i):
            guard !estrellasTomadas.contains(i) else { return }
            estrellasTomadas.insert(i)
            score += Self.puntosEstrella
            Haptics.success()
            Sonido.play(.moneda)
            fx.estallido(en: centro, color: Arcade.yellow, cantidad: 16, velocidad: 180, vida: 0.5)
            letreros.append(Letrero(texto: "+\(Self.puntosEstrella)", x: fisica.x + 0.5, y: fisica.y + 1.6, nace: tiempo, color: Arcade.yellow))
        case .choque:
            choca()
        }
    }

    private func choca() {
        vidas -= 1
        chocoEnNivel = true
        Haptics.thud()
        Haptics.error()
        Sonido.play(.choque)
        Impacto.golpe(.medio, color: Arcade.red)
        let centro = punto(x: fisica.x + 0.5, y: fisica.y + 0.5)
        fx.estallido(en: centro, color: colorJugador, cantidad: 34, velocidad: 260, lado: 6, vida: 0.8, gravedad: 260)
        fx.estallido(en: centro, color: .white, cantidad: 12, velocidad: 180, lado: 4, vida: 0.5)
        fx.onda(en: centro, color: Arcade.red, radio: 50)
        estela.removeAll()
        if vidas <= 0 {
            cambia(a: .fin)
            isOver = true
        } else {
            cambia(a: .chocando)
        }
    }

    private func revive() {
        intentos += 1
        intentoNivel += 1
        fisica = RitmoCuboFisica(x: Double(bandera))
        giro = 0
        estela.removeAll()
        fx.limpia()
        Sonido.play(.toque, notas: 4)
        cambia(a: .presentando)
        desdeFase = tiempo - Self.presentacion + 0.5
    }

    private func supera() {
        var ganados = Self.puntosNivel * vuelta
        score += Self.puntosNivel * vuelta
        if !chocoEnNivel {
            ganados += Self.puntosSinChocar
            score += Self.puntosSinChocar
        }
        vidas = min(Self.vidasMaximas, vidas + 1)
        Haptics.success()
        Sonido.play(.nivel)
        Impacto.golpe(.leve, color: nivel.color)
        let centro = punto(x: fisica.x + 0.5, y: fisica.y + 0.5)
        fx.estallido(en: centro, color: nivel.color, cantidad: 40, velocidad: 280, lado: 5, vida: 0.9)
        fx.estallido(en: centro, color: Arcade.yellow, cantidad: 24, velocidad: 220, lado: 4, vida: 0.7)
        letreros.append(Letrero(texto: "+\(ganados)", x: fisica.x + 0.5, y: fisica.y + 2, nace: tiempo, color: Arcade.yellow))
        cambia(a: .nivelSuperado)
    }

    private func siguienteNivel() {
        indiceNivel += 1
        if indiceNivel >= RitmoCuboNivel.todos.count {
            indiceNivel = 0
            vuelta += 1
        }
        fisica = RitmoCuboFisica()
        mejorColumna = 0
        intentoNivel = 1
        bandera = 0
        estrellasTomadas = []
        chocoEnNivel = false
        giro = 0
        estela.removeAll()
        fx.limpia()
        Sonido.play(.empezar)
        cambia(a: .presentando)
    }

    /// Giro del cubo en el aire (media vuelta por salto) y estela.
    private func animaCubo(_ dt: Double) {
        if fisica.enSuelo {
            let recto = (giro / 90).rounded() * 90
            giro += (recto - giro) * min(1, dt * 20)
        } else {
            giro += 415 * dt
        }
        if tiempo - ultimaEstela > 0.03 {
            ultimaEstela = tiempo
            estela.append(CGPoint(x: fisica.x, y: fisica.y))
            if estela.count > 8 { estela.removeFirst() }
        }
    }

    // MARK: Cámara

    /// Columna del borde izquierdo de la cancha.
    var camara: Double { fisica.x - Self.detras }

    /// Punto del mundo (casillas) en la cancha.
    func punto(x: Double, y: Double) -> CGPoint {
        CGPoint(x: CGFloat(x - camara) * Self.casilla, y: piso - CGFloat(y) * Self.casilla)
    }

    // MARK: Para pruebas

    /// Corre `segundos` de juego en cuadros de 1/60.
    func simula(segundos: Double) {
        for _ in 0..<Int(segundos * 60) { update(dt: 1.0 / 60) }
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext) {
        RitmoCuboRenderer(engine: self).draw(ctx, size: fieldSize)
    }

    func drawText(_ ctx: GraphicsContext) {
        RitmoCuboRenderer(engine: self).drawText(ctx, size: fieldSize)
    }
}
