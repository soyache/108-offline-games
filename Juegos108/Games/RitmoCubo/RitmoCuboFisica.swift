import Foundation

/// Movimiento del cubo, sin dibujo ni sonido, para que las pruebas puedan simular y buscar
/// cómo pasar cada nivel. Todo va en casillas: el cubo mide 1 x 1 y el piso está en `y = 0`.
///
/// Corre siempre en pasos fijos de `paso` segundos, así un salto mide lo mismo en cualquier teléfono.
struct RitmoCuboFisica: Hashable {
    // MARK: Reglas

    /// Casillas por segundo a velocidad 1.
    static let velocidadBase = 8.6
    static let gravedad = 100.4
    /// Velocidad de salto: sube ~2,2 casillas y avanza ~3,7 en el aire (pasa tres picos).
    static let salto = 21.0
    static let trampolin = 21.0 * 1.42
    static let esfera = 21.0 * 0.98
    static let caidaMaxima = 26.0
    static let paso = 1.0 / 240.0
    /// Si el cubo cae y su base está a menos de esto del techo de un bloque, se sube encima.
    static let tolerancia = 0.42

    enum Evento: Equatable {
        case salto
        case aterriza
        case trampolin(Int)
        case esfera(Int)
        case estrella(Int)
        case choque
    }

    var x: Double = 0
    var y: Double = 0
    var vy: Double = 0
    var enSuelo = true
    /// Toque guardado: sirve para saltar o para usar una esfera mientras se mantiene el dedo.
    var guardado = false
    var muerto = false
    /// Trampolines, esferas y estrellas ya usados en este intento (índices de objetos).
    var usados: Set<Int> = []

    init(x: Double = 0) {
        self.x = x
    }

    /// El dedo bajó.
    mutating func aprieta() {
        guardado = true
    }

    /// El dedo se levantó: ya no salta solo ni usa esferas.
    mutating func suelta() {
        guardado = false
    }

    /// Avanza un paso fijo. `sosteniendo`: el dedo está abajo (salta en cuanto toca suelo).
    @discardableResult
    mutating func avanza(en nivel: RitmoCuboNivel, sosteniendo: Bool, velocidad: Double) -> [Evento] {
        guard !muerto else { return [] }
        var eventos: [Evento] = []
        let dt = Self.paso
        let estabaEnSuelo = enSuelo
        vy = max(-Self.caidaMaxima, vy - Self.gravedad * dt)
        y += vy * dt
        x += Self.velocidadBase * velocidad * dt
        enSuelo = false
        if y <= 0 {
            y = 0
            vy = 0
            enSuelo = true
        }

        let columna = Int(x.rounded(.down))
        let cerca = nivel.cerca(desde: columna - 1, hasta: columna + 1)
        var solido = Caja(x0: x + 0.04, y0: y, x1: x + 0.96, y1: y + 1)
        for i in cerca {
            let o = nivel.objetos[i]
            guard o.tipo == .bloque else { continue }
            let bloque = Caja(x0: Double(o.x), y0: Double(o.y), x1: Double(o.x + 1), y1: Double(o.y + 1))
            guard solido.toca(bloque) else { continue }
            if vy <= 0 && y >= bloque.y1 - Self.tolerancia {
                y = bloque.y1
                vy = 0
                enSuelo = true
                solido = Caja(x0: x + 0.04, y0: y, x1: x + 0.96, y1: y + 1)
            } else {
                muerto = true
                return [.choque]
            }
        }

        let herida = Caja(x0: x + 0.18, y0: y + 0.08, x1: x + 0.82, y1: y + 0.86)
        let alcance = Caja(x0: x - 0.1, y0: y - 0.1, x1: x + 1.1, y1: y + 1.1)
        for i in cerca {
            let o = nivel.objetos[i]
            let ox = Double(o.x), oy = Double(o.y)
            switch o.tipo {
            case .bloque:
                break
            case .pico:
                if herida.toca(Caja(x0: ox + 0.36, y0: oy, x1: ox + 0.64, y1: oy + 0.55)) {
                    muerto = true
                    return [.choque]
                }
            case .picoColgado:
                if herida.toca(Caja(x0: ox + 0.36, y0: oy + 0.45, x1: ox + 0.64, y1: oy + 1)) {
                    muerto = true
                    return [.choque]
                }
            case .trampolin:
                if !usados.contains(i), solido.toca(Caja(x0: ox, y0: oy, x1: ox + 1, y1: oy + 0.3)) {
                    vy = Self.trampolin
                    enSuelo = false
                    usados.insert(i)
                    eventos.append(.trampolin(i))
                }
            case .esfera:
                if guardado, !usados.contains(i), alcance.toca(Caja(x0: ox + 0.1, y0: oy + 0.1, x1: ox + 0.9, y1: oy + 0.9)) {
                    vy = Self.esfera
                    enSuelo = false
                    guardado = false
                    usados.insert(i)
                    eventos.append(.esfera(i))
                }
            case .estrella:
                if !usados.contains(i), alcance.toca(Caja(x0: ox + 0.15, y0: oy + 0.15, x1: ox + 0.85, y1: oy + 0.85)) {
                    usados.insert(i)
                    eventos.append(.estrella(i))
                }
            }
        }

        if enSuelo && !estabaEnSuelo { eventos.append(.aterriza) }
        if enSuelo && sosteniendo {
            vy = Self.salto
            enSuelo = false
            guardado = false
            eventos.append(.salto)
        }
        return eventos
    }

    struct Caja {
        let x0, y0, x1, y1: Double
        func toca(_ o: Caja) -> Bool { x0 < o.x1 && x1 > o.x0 && y0 < o.y1 && y1 > o.y0 }
    }
}
