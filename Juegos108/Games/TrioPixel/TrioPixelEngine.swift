import Foundation

/// Generador con semilla (SplitMix64): el tablero se puede repetir en las pruebas.
struct TrioPixelRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Fichas especiales que salen al juntar más de 3.
enum TrioPixelEspecial: Equatable {
    /// 4 en fila: al estallar borra su fila.
    case rayoH
    /// 4 en columna: al estallar borra su columna.
    case rayoV
    /// En forma de L o T: al estallar borra un cuadro de 3 × 3.
    case bomba
    /// 5 en línea: no tiene color; cambiada con una ficha, borra todas las de ese color.
    case prisma
}

struct TrioPixelPieza: Equatable, Identifiable {
    let id: Int
    /// Color (0…tipos-1). El prisma usa -1.
    var tipo: Int
    var especial: TrioPixelEspecial?
}

struct TrioPixelPos: Hashable, Comparable {
    var r: Int
    var c: Int

    static func < (a: Self, b: Self) -> Bool { (a.r, a.c) < (b.r, b.c) }

    func esVecina(de o: Self) -> Bool { abs(r - o.r) + abs(c - o.c) == 1 }
}

/// Lo que pasó en un paso de la cascada (para dibujar estallidos y sumar puntos).
struct TrioPixelPaso {
    var borradas: [TrioPixelPos: TrioPixelPieza] = [:]
    var creadas: [TrioPixelPos: TrioPixelPieza] = [:]
    var activadas: [TrioPixelEspecial] = []
    var puntos = 0
}

/// Tablero de 8 × 8 con las reglas de juntar 3 o más. Fila 0 es la de arriba.
struct TrioPixelTablero {
    static let filas = 8
    static let columnas = 8

    private(set) var celdas: [[TrioPixelPieza?]]
    let tipos: Int
    var rng: TrioPixelRNG
    private var siguienteID = 0

    init(tipos: Int, semilla: UInt64) {
        self.tipos = tipos
        self.rng = TrioPixelRNG(state: semilla)
        self.celdas = Array(repeating: Array(repeating: nil, count: Self.columnas), count: Self.filas)
        llenarSinGrupos()
    }

    /// Para pruebas: tablero armado a mano.
    init(colores: Int, semilla: UInt64, mapa: [[Int]], especiales: [TrioPixelPos: TrioPixelEspecial] = [:]) {
        self.tipos = colores
        self.rng = TrioPixelRNG(state: semilla)
        self.celdas = []
        for (r, fila) in mapa.enumerated() {
            var row: [TrioPixelPieza?] = []
            for (c, t) in fila.enumerated() {
                let e = especiales[TrioPixelPos(r: r, c: c)]
                row.append(TrioPixelPieza(id: siguienteID, tipo: e == .prisma ? -1 : t, especial: e))
                siguienteID += 1
            }
            celdas.append(row)
        }
    }

    subscript(_ p: TrioPixelPos) -> TrioPixelPieza? {
        get { celdas[p.r][p.c] }
        set { celdas[p.r][p.c] = newValue }
    }

    static func dentro(_ p: TrioPixelPos) -> Bool {
        p.r >= 0 && p.r < filas && p.c >= 0 && p.c < columnas
    }

    static var todas: [TrioPixelPos] {
        (0..<filas).flatMap { r in (0..<columnas).map { TrioPixelPos(r: r, c: $0) } }
    }

    private mutating func nueva(tipo: Int, especial: TrioPixelEspecial? = nil) -> TrioPixelPieza {
        defer { siguienteID += 1 }
        return TrioPixelPieza(id: siguienteID, tipo: tipo, especial: especial)
    }

    private mutating func tipoAlAzar() -> Int { Int.random(in: 0..<tipos, using: &rng) }

    // MARK: Llenar

    private mutating func llenarSinGrupos() {
        for _ in 0..<50 {
            for r in 0..<Self.filas {
                for c in 0..<Self.columnas {
                    var t = tipoAlAzar()
                    var intentos = 0
                    while intentos < 20 && formaFila(t, r, c) {
                        t = tipoAlAzar()
                        intentos += 1
                    }
                    celdas[r][c] = nueva(tipo: t)
                }
            }
            if hayJugada { return }
        }
    }

    /// Poner `t` en (r, c) haría 3 seguidas con las de la izquierda o las de arriba.
    private func formaFila(_ t: Int, _ r: Int, _ c: Int) -> Bool {
        if c >= 2, celdas[r][c - 1]?.tipo == t, celdas[r][c - 2]?.tipo == t { return true }
        if r >= 2, celdas[r - 1][c]?.tipo == t, celdas[r - 2][c]?.tipo == t { return true }
        return false
    }

    // MARK: Grupos

    struct Grupo {
        var celdas: Set<TrioPixelPos>
        var largoH = 0
        var largoV = 0
        var tipo: Int
    }

    /// Todas las filas o columnas de 3 o más del mismo color, unidas cuando se tocan (L, T).
    func grupos() -> [Grupo] {
        var corridas: [(Set<TrioPixelPos>, Bool, Int)] = []
        for r in 0..<Self.filas {
            var c = 0
            while c < Self.columnas {
                guard let t = celdas[r][c]?.tipo, t >= 0 else { c += 1; continue }
                var fin = c
                while fin + 1 < Self.columnas, celdas[r][fin + 1]?.tipo == t { fin += 1 }
                if fin - c + 1 >= 3 { corridas.append((Set((c...fin).map { TrioPixelPos(r: r, c: $0) }), true, t)) }
                c = fin + 1
            }
        }
        for c in 0..<Self.columnas {
            var r = 0
            while r < Self.filas {
                guard let t = celdas[r][c]?.tipo, t >= 0 else { r += 1; continue }
                var fin = r
                while fin + 1 < Self.filas, celdas[fin + 1][c]?.tipo == t { fin += 1 }
                if fin - r + 1 >= 3 { corridas.append((Set((r...fin).map { TrioPixelPos(r: $0, c: c) }), false, t)) }
                r = fin + 1
            }
        }
        var grupos: [Grupo] = []
        for (set, horizontal, t) in corridas {
            var g = Grupo(celdas: set, largoH: horizontal ? set.count : 0, largoV: horizontal ? 0 : set.count, tipo: t)
            // Unir con los grupos del mismo color que comparten casilla.
            var resto: [Grupo] = []
            for otro in grupos {
                if otro.tipo == t, !otro.celdas.isDisjoint(with: g.celdas) {
                    g.celdas.formUnion(otro.celdas)
                    g.largoH = max(g.largoH, otro.largoH)
                    g.largoV = max(g.largoV, otro.largoV)
                } else {
                    resto.append(otro)
                }
            }
            resto.append(g)
            grupos = resto
        }
        return grupos
    }

    /// Qué especial deja un grupo.
    static func especial(de g: Grupo) -> TrioPixelEspecial? {
        if g.largoH >= 5 || g.largoV >= 5 { return .prisma }
        if g.largoH >= 3 && g.largoV >= 3 { return .bomba }
        if g.largoH == 4 { return .rayoH }
        if g.largoV == 4 { return .rayoV }
        return nil
    }

    // MARK: Jugadas

    /// Hay 3 seguidas que pasan por `p`.
    private func grupoEn(_ p: TrioPixelPos) -> Bool {
        guard let t = self[p]?.tipo, t >= 0 else { return false }
        var h = 1, v = 1
        var c = p.c - 1
        while c >= 0, celdas[p.r][c]?.tipo == t { h += 1; c -= 1 }
        c = p.c + 1
        while c < Self.columnas, celdas[p.r][c]?.tipo == t { h += 1; c += 1 }
        var r = p.r - 1
        while r >= 0, celdas[r][p.c]?.tipo == t { v += 1; r -= 1 }
        r = p.r + 1
        while r < Self.filas, celdas[r][p.c]?.tipo == t { v += 1; r += 1 }
        return h >= 3 || v >= 3
    }

    /// Cambiar estas dos fichas vale (forma grupo, o usa un prisma, o junta dos especiales).
    func cambioValido(_ a: TrioPixelPos, _ b: TrioPixelPos) -> Bool {
        guard Self.dentro(a), Self.dentro(b), a.esVecina(de: b), let pa = self[a], let pb = self[b] else { return false }
        if pa.especial == .prisma || pb.especial == .prisma { return true }
        if pa.especial != nil && pb.especial != nil { return true }
        var copia = self
        copia[a] = pb
        copia[b] = pa
        return copia.grupoEn(a) || copia.grupoEn(b)
    }

    /// Una jugada que sirve, para dar pistas.
    var pista: (TrioPixelPos, TrioPixelPos)? {
        for p in Self.todas {
            for q in [TrioPixelPos(r: p.r, c: p.c + 1), TrioPixelPos(r: p.r + 1, c: p.c)] where Self.dentro(q) {
                if cambioValido(p, q) { return (p, q) }
            }
        }
        return nil
    }

    var hayJugada: Bool { pista != nil }

    /// Cambia las fichas (aunque no valga: la vista las regresa con `cambiar` otra vez).
    mutating func cambiar(_ a: TrioPixelPos, _ b: TrioPixelPos) {
        let pa = self[a]
        self[a] = self[b]
        self[b] = pa
    }

    // MARK: Resolver

    /// Un paso de la cascada: borra los grupos (y lo que alcancen los especiales) y deja los especiales nuevos.
    /// `cambio` es la jugada recién hecha (solo en el primer paso): ahí nace el especial y se activan prismas.
    /// Devuelve nil si no había nada que borrar.
    mutating func resolver(cambio: (TrioPixelPos, TrioPixelPos)? = nil) -> TrioPixelPaso? {
        var paso = TrioPixelPaso()
        var borrar = Set<TrioPixelPos>()
        var protegidas = Set<TrioPixelPos>()
        var nuevas: [TrioPixelPos: TrioPixelPieza] = [:]

        // Jugadas con especiales que no necesitan grupo.
        if let (a, b) = cambio, let pa = self[a], let pb = self[b] {
            if pa.especial == .prisma || pb.especial == .prisma {
                let (prisma, otra) = pa.especial == .prisma ? (a, pb) : (b, pa)
                borrar.insert(prisma)
                if otra.especial == .prisma {
                    borrar.formUnion(Self.todas) // dos prismas: todo el tablero
                } else {
                    borrar.insert(prisma == a ? b : a)
                    for p in Self.todas where self[p]?.tipo == otra.tipo { borrar.insert(p) }
                }
            } else if pa.especial != nil && pb.especial != nil {
                borrar.formUnion([a, b])
            }
        }

        for g in grupos() {
            borrar.formUnion(g.celdas)
            guard let e = Self.especial(de: g) else { continue }
            // El especial nace donde se movió la ficha, o en medio del grupo.
            let lugar = [cambio?.0, cambio?.1].compactMap { $0 }.first { g.celdas.contains($0) }
                ?? g.celdas.sorted()[g.celdas.count / 2]
            guard !protegidas.contains(lugar) else { continue }
            protegidas.insert(lugar)
            nuevas[lugar] = nueva(tipo: e == .prisma ? -1 : g.tipo, especial: e)
            paso.puntos += 60
        }
        guard !borrar.isEmpty else { return nil }

        // Los especiales borrados estallan y pueden encadenar otros.
        var pendientes = Array(borrar)
        var hechas = Set<TrioPixelPos>()
        while let p = pendientes.popLast() {
            guard !hechas.contains(p) else { continue }
            hechas.insert(p)
            guard let pieza = self[p], let e = pieza.especial else { continue }
            paso.activadas.append(e)
            var alcance: [TrioPixelPos] = []
            switch e {
            case .rayoH: alcance = (0..<Self.columnas).map { TrioPixelPos(r: p.r, c: $0) }
            case .rayoV: alcance = (0..<Self.filas).map { TrioPixelPos(r: $0, c: p.c) }
            case .bomba:
                for dr in -1...1 { for dc in -1...1 { alcance.append(TrioPixelPos(r: p.r + dr, c: p.c + dc)) } }
            case .prisma:
                // Estalló sin cambiarlo: se lleva el color más común.
                var cuenta = [Int: Int]()
                for q in Self.todas { if let t = self[q]?.tipo, t >= 0 { cuenta[t, default: 0] += 1 } }
                if let t = cuenta.max(by: { $0.value < $1.value })?.key {
                    alcance = Self.todas.filter { self[$0]?.tipo == t }
                }
            }
            for q in alcance where Self.dentro(q) && !borrar.contains(q) {
                borrar.insert(q)
                pendientes.append(q)
            }
        }

        for p in borrar where !protegidas.contains(p) {
            if let pieza = self[p] { paso.borradas[p] = pieza }
            self[p] = nil
        }
        for (p, pieza) in nuevas {
            if let vieja = self[p] { paso.borradas[p] = vieja }
            self[p] = pieza
        }
        paso.creadas = nuevas
        paso.puntos += paso.borradas.count * 10
        return paso
    }

    /// Las fichas caen y entran nuevas por arriba.
    mutating func caer() {
        for c in 0..<Self.columnas {
            var pila: [TrioPixelPieza] = []
            for r in (0..<Self.filas).reversed() {
                if let p = celdas[r][c] { pila.append(p) }
            }
            for r in (0..<Self.filas).reversed() {
                let k = Self.filas - 1 - r
                if k < pila.count {
                    celdas[r][c] = pila[k]
                } else {
                    celdas[r][c] = nueva(tipo: tipoAlAzar())
                }
            }
        }
    }

    /// Revuelve los colores cuando ya no hay jugadas (los especiales se quedan donde están).
    mutating func mezclar() {
        for _ in 0..<100 {
            var colores = Self.todas.compactMap { self[$0] }.filter { $0.especial == nil }.map(\.tipo)
            colores.shuffle(using: &rng)
            for p in Self.todas where self[p]?.especial == nil {
                self[p]?.tipo = colores.removeLast()
            }
            if grupos().isEmpty && hayJugada { return }
        }
        llenarSinGrupos()
    }
}
