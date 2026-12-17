import SwiftUI

/// Niveles de Ritmo Cubo.
///
/// Cada nivel se arma con tramos dibujados en texto (6 filas, la de abajo toca el piso):
/// `#` bloque, `^` pico, `v` pico colgado, `=` trampolín, `o` esfera de salto, `*` estrella.
/// Todos los tramos y niveles están probados: `RitmoCuboTests` busca una forma de pasarlos.
struct RitmoCuboNivel {
    enum Tipo: Character, Equatable {
        case bloque = "#"
        case pico = "^"
        case picoColgado = "v"
        case trampolin = "="
        case esfera = "o"
        case estrella = "*"
    }

    struct Objeto: Equatable {
        let tipo: Tipo
        /// Columna (casillas desde el inicio del nivel).
        let x: Int
        /// Fila desde el piso (0 = apoyado en el piso).
        let y: Int
    }

    let numero: Int
    let nombre: String
    /// Color del nivel: piso, bloques y fondo.
    let color: Color
    let colorOscuro: Color
    /// Multiplicador de velocidad del nivel.
    let velocidad: Double
    let objetos: [Objeto]
    /// Largo en casillas: al llegar aquí se gana el nivel.
    let largo: Int
    /// Columnas de las banderas (se revive en la última que pasaste).
    let banderas: [Int]
    /// Índices de `objetos` por columna, para revisar choques solo cerca del cubo.
    private let porColumna: [Int: [Int]]

    static let filas = 6
    /// Casillas vacías entre un tramo y otro.
    static let separacion = 3
    static let inicio = 8
    static let final = 10
    /// Cada cuántos tramos hay bandera.
    static let tramosPorBandera = 4

    init(numero: Int, nombre: String, color: Color, colorOscuro: Color, velocidad: Double, tramos: [String]) {
        var filas = Array(repeating: String(repeating: ".", count: Self.inicio), count: Self.filas)
        var banderas: [Int] = []
        for (i, nombreTramo) in tramos.enumerated() {
            guard let tramo = Self.tramos[nombreTramo] else {
                assertionFailure("Falta el tramo \(nombreTramo)")
                continue
            }
            if i > 0 && i.isMultiple(of: Self.tramosPorBandera) {
                banderas.append(filas[0].count)
            }
            for f in 0..<Self.filas {
                filas[f] += tramo[f] + String(repeating: ".", count: Self.separacion)
            }
        }
        for f in 0..<Self.filas { filas[f] += String(repeating: ".", count: Self.final) }
        self.init(numero: numero, nombre: nombre, color: color, colorOscuro: colorOscuro, velocidad: velocidad, filas: filas, banderas: banderas)
    }

    /// Nivel a partir de sus filas (la última es la del piso).
    init(numero: Int = 0, nombre: String = "PRUEBA", color: Color = Arcade.cyan, colorOscuro: Color = Arcade.darkBlue,
         velocidad: Double = 1, filas: [String], banderas: [Int] = []) {
        self.numero = numero
        self.nombre = nombre
        self.color = color
        self.colorOscuro = colorOscuro
        self.velocidad = velocidad
        var objetos: [Objeto] = []
        for (f, fila) in filas.enumerated() {
            let y = filas.count - 1 - f
            for (x, letra) in fila.enumerated() {
                if let tipo = Tipo(rawValue: letra) { objetos.append(Objeto(tipo: tipo, x: x, y: y)) }
            }
        }
        self.objetos = objetos
        largo = filas.map(\.count).max() ?? 0
        self.banderas = banderas
        var mapa: [Int: [Int]] = [:]
        for (i, o) in objetos.enumerated() { mapa[o.x, default: []].append(i) }
        porColumna = mapa
    }

    /// Objetos (índices) entre las columnas `desde` y `hasta`, inclusive.
    func cerca(desde: Int, hasta: Int) -> [Int] {
        guard desde <= hasta else { return [] }
        return (desde...hasta).flatMap { porColumna[$0] ?? [] }
    }

    var estrellas: Int { objetos.filter { $0.tipo == .estrella }.count }

    // MARK: Tramos

    static let tramos: [String: [String]] = [
        // Fáciles
        "pico": ["......", "......", "......", "......", "......", "...^.."],
        "dospicos": [".......", ".......", ".......", ".......", ".......", "...^^.."],
        "escalon": [".........", ".........", ".........", ".........", ".........", "...####.."],
        "escalon2": ["...........", "...........", "...........", "...........", ".....###...", "...#####..."],
        "estrella1": ["........", "........", "........", "....*...", "........", "...^...."],
        "bloquepico": ["..........", "..........", "..........", "..........", "..........", "...#^^#..."],
        // Medios
        "trespicos": ["........", "........", "........", "........", "........", "...^^^.."],
        "escalera": [".............", ".............", ".............", ".......###...", ".....#####...", "...#######^^."],
        "torre": ["..........", "..........", "..........", "...=......", "...#......", "...##^^^.."],
        "rebote": ["..........", "..........", "..........", "..........", "..........", "...=..###."],
        "esfera": ["..........", "..........", "..........", ".....o....", "..........", "...^^^^^.."],
        "techo": ["............", "............", "..vvvvvvv...", "............", "............", "..#######..."],
        "pozo": [".............", ".............", ".............", ".............", ".............", "..###^^^###.."],
        "pasillo": ["..............", "..............", "..............", "..............", "....*.........", "..##.^.##.^..."],
        // Difíciles
        "doblesfera": [".............", ".............", ".......o.....", "....o........", ".............", "..^^^^^^^^^.."],
        "muro": ["..........", "..........", "..........", "......#...", "......#...", "...=..#^^."],
        "zigzag": ["...............", "...............", ".........###...", ".....###.......", "..###..........", "..^^^^^^^^^^^.."],
        "cuevita": ["..............", "..............", "..vvv..vvv....", "..............", "..............", "..###..###..^."],
        "almohadas": ["..............", "..............", "..............", "..............", "..............", "..=..=..=..^^."],
        "subida": ["................", "................", "..........####..", ".......###......", "....###.........", "..^^^^^^^^^^^^.."],
        "esferatorre": ["............", ".......*....", "...o........", "............", "...######...", "..^######^.."],
    ]

    // MARK: Niveles

    static let todos: [RitmoCuboNivel] = [
        RitmoCuboNivel(numero: 1, nombre: "NEÓN", color: Arcade.cyan, colorOscuro: Arcade.darkBlue, velocidad: 1, tramos: [
            "pico", "dospicos", "escalon", "estrella1", "pico", "bloquepico", "escalon2", "dospicos",
            "rebote", "pico", "estrella1", "escalon", "trespicos", "escalon2", "rebote", "dospicos",
        ]),
        RitmoCuboNivel(numero: 2, nombre: "FUEGO", color: Arcade.orange, colorOscuro: Arcade.darkRed, velocidad: 1, tramos: [
            "dospicos", "torre", "trespicos", "esfera", "escalera", "techo", "pozo", "estrella1", "rebote",
            "pasillo", "esfera", "torre", "almohadas", "escalera", "trespicos", "pozo", "techo", "muro",
        ]),
        RitmoCuboNivel(numero: 3, nombre: "COSMOS", color: Arcade.magenta, colorOscuro: Color(hex: 0x3A0A4A), velocidad: 1.12, tramos: [
            "trespicos", "doblesfera", "muro", "zigzag", "esferatorre", "cuevita", "almohadas", "pasillo", "subida",
            "esfera", "techo", "doblesfera", "zigzag", "muro", "pozo", "subida", "cuevita", "esferatorre",
        ]),
    ]
}
