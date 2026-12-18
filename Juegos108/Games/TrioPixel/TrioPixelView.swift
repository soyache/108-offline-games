import SwiftUI

extension PuzzleLevel {
    /// Colores distintos y jugadas por partida.
    var trioPixelReglas: (colores: Int, jugadas: Int) {
        switch self {
        case .easy: (5, 30)
        case .medium: (6, 25)
        case .hard: (6, 18)
        }
    }
}

@MainActor
@Observable
final class TrioPixelGame {
    let session: GameSession
    private(set) var level: PuzzleLevel?
    private(set) var tablero: TrioPixelTablero?
    private(set) var puntos = 0
    private(set) var jugadas = 0
    private(set) var combo = 0
    private(set) var ocupado = false
    private(set) var isOver = false
    private(set) var pistasRestantes = 3
    var seleccion: TrioPixelPos?
    /// Casillas que parpadean como pista.
    var pista: [TrioPixelPos] = []
    var banner: String?
    /// Estallidos sobre el tablero.
    @ObservationIgnored let fx = FxTablero()

    init(session: GameSession) {
        self.session = session
    }

    func choose(_ level: PuzzleLevel, semilla: UInt64 = .random(in: 1...UInt64.max)) {
        self.level = level
        let reglas = level.trioPixelReglas
        tablero = TrioPixelTablero(tipos: reglas.colores, semilla: semilla)
        jugadas = reglas.jugadas
    }

    // MARK: Entrada

    func tocar(_ p: TrioPixelPos) {
        guard !ocupado, !isOver else { return }
        if let s = seleccion {
            seleccion = nil
            if s != p, s.esVecina(de: p) { intentar(s, p); return }
            if s == p { Haptics.selection(); return }
        }
        seleccion = p
        Haptics.selection()
        Sonido.play(.seleccion)
    }

    func deslizar(desde p: TrioPixelPos, dr: Int, dc: Int) {
        let q = TrioPixelPos(r: p.r + dr, c: p.c + dc)
        guard TrioPixelTablero.dentro(q) else { return }
        seleccion = nil
        intentar(p, q)
    }

    func darPista() {
        guard !ocupado, !isOver, pistasRestantes > 0, let (a, b) = tablero?.pista else { return }
        pistasRestantes -= 1
        pista = [a, b]
        Sonido.play(.revelar)
        Task {
            guard await session.wait(.seconds(2)) else { return }
            pista = []
        }
    }

    func terminarYa() {
        guard !isOver else { return }
        isOver = true
        session.finishSolo(score: puntos, level: level?.rawValue)
    }

    // MARK: Jugada

    private func intentar(_ a: TrioPixelPos, _ b: TrioPixelPos) {
        guard !ocupado, !isOver, var t = tablero, a.esVecina(de: b) else { return }
        ocupado = true
        pista = []
        let valido = t.cambioValido(a, b)
        t.cambiar(a, b)
        withAnimation(.linear(duration: 0.14)) { tablero = t }
        Task {
            guard await session.wait(.milliseconds(160)) else { return }
            guard valido else {
                // No junta nada: las fichas regresan.
                Haptics.error()
                Sonido.play(.error)
                t.cambiar(a, b)
                withAnimation(.linear(duration: 0.14)) { tablero = t }
                guard await session.wait(.milliseconds(160)) else { return }
                ocupado = false
                return
            }
            jugadas -= 1
            Haptics.tap()
            await cascada(cambio: (a, b))
        }
    }

    private func cascada(cambio: (TrioPixelPos, TrioPixelPos)) async {
        guard var t = tablero else { return }
        combo = 0
        var primer: (TrioPixelPos, TrioPixelPos)? = cambio
        while let paso = t.resolver(cambio: primer) {
            primer = nil
            combo += 1
            puntos += paso.puntos * combo
            efectos(paso)
            withAnimation(.linear(duration: 0.14)) { tablero = t }
            guard await session.wait(.milliseconds(200)) else { return }
            t.caer()
            withAnimation(.easeIn(duration: 0.2)) { tablero = t }
            guard await session.wait(.milliseconds(240)) else { return }
        }
        if combo >= 3 {
            banner = combo >= 5 ? "¡Increíble ×\(combo)!" : "¡Cadena ×\(combo)!"
            Sonido.play(.linea)
        }
        if !t.hayJugada {
            banner = "Sin jugadas: ¡a revolver!"
            Sonido.play(.giro)
            guard await session.wait(.milliseconds(700)) else { return }
            t.mezclar()
            withAnimation(.linear(duration: 0.2)) { tablero = t }
        }
        if banner != nil {
            Task {
                guard await session.wait(.milliseconds(1100)) else { return }
                banner = nil
            }
        }
        ocupado = false
        if jugadas <= 0 { fin() }
    }

    private func efectos(_ paso: TrioPixelPaso) {
        let n = TrioPixelTablero.columnas
        for (p, pieza) in paso.borradas {
            fx.lanza(casilla: p.r * n + p.c, columnas: n, filas: TrioPixelTablero.filas,
                     color: TrioPixelPiezaView.color(pieza.tipo), cantidad: 6, alcance: 0.08)
        }
        let grande = paso.activadas.contains(.prisma) || paso.activadas.contains(.bomba)
        if !paso.activadas.isEmpty {
            Haptics.thud()
            Sonido.play(grande ? .explosion : .disparo)
            Impacto.golpe(grande ? .medio : .leve, color: grande ? Arcade.magenta : Arcade.cyan)
        } else {
            Haptics.hit()
            // Cada eslabón de la cadena suena más agudo.
            Sonido.play(.combinar, notas: min(14, (combo - 1) * 2))
        }
        if !paso.creadas.isEmpty { Sonido.play(.poder) }
    }

    private func fin() {
        isOver = true
        banner = "¡Sin jugadas!"
        Haptics.success()
        Sonido.play(.nivel)
        Impacto.golpe(.medio, color: Arcade.yellow)
        Task {
            guard await session.wait(.milliseconds(1500)) else { return }
            session.finishSolo(score: puntos, level: level?.rawValue)
        }
    }
}

struct TrioPixelView: View {
    let session: GameSession
    @State private var game: TrioPixelGame
    @State private var confirmEnd = false
    @AppStorage("puzzle.triopixel.level") private var lastLevel = PuzzleLevel.easy.rawValue

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: TrioPixelGame(session: session))
    }

    var body: some View {
        if game.level == nil {
            PuzzleLevelPicker(definition: session.definition, details: { level in
                let r = level.trioPixelReglas
                return "\(r.colores) colores · \(r.jugadas) jugadas"
            }) { level in
                lastLevel = level.rawValue
                withAnimation(.linear(duration: 0.14)) { game.choose(level) }
            }
        } else {
            FoldAwareSplit {
                TrioPixelBoardView(game: game)
                    .padding(12)
            } secondary: {
                PuzzleHUD(
                    session: session,
                    stats: [
                        ("Puntos", "\(game.puntos)"),
                        ("Jugadas", "\(game.jugadas)"),
                        ("Nivel", game.level?.title ?? ""),
                    ],
                    message: "Desliza una ficha para juntar 3 o más del mismo color",
                    level: game.level,
                    actions: [
                        AccionBarra(titulo: "Pista (\(game.pistasRestantes))", simbolo: "lightbulb.fill", corto: "Pista",
                                    habilitado: game.pistasRestantes > 0 && !game.ocupado && !game.isOver) { game.darPista() },
                        AccionBarra(titulo: "Terminar", simbolo: "flag.checkered", habilitado: !game.isOver) { confirmEnd = true },
                    ]
                )
            }
            .arcadeDialog(
                "¿Terminar la partida?", isPresented: $confirmEnd,
                message: "Se guarda tu puntaje de ahora.", confirm: "Terminar", cancel: "Seguir jugando"
            ) { game.terminarYa() }
        }
    }
}

struct TrioPixelBoardView: View {
    let game: TrioPixelGame
    @State private var arrastreUsado = false
    @State private var parpadeo = false

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let n = CGFloat(TrioPixelTablero.columnas)
            let cell = side / n
            ZStack(alignment: .topLeading) {
                // Cuadrícula de fondo
                Canvas { ctx, size in
                    for p in TrioPixelTablero.todas where (p.r + p.c) % 2 == 0 {
                        ctx.fill(Path(CGRect(x: CGFloat(p.c) * cell, y: CGFloat(p.r) * cell, width: cell, height: cell)),
                                 with: .color(Arcade.darkBlue.opacity(0.55)))
                    }
                }
                if let t = game.tablero {
                    ForEach(piezas(t)) { item in
                        TrioPixelPiezaView(pieza: item.pieza, size: cell)
                            .offset(x: CGFloat(item.pos.c) * cell, y: CGFloat(item.pos.r) * cell)
                            .transition(.asymmetric(insertion: .offset(y: -cell * 2).combined(with: .opacity), removal: .scale(scale: 0.2).combined(with: .opacity)))
                    }
                }
                if let s = game.seleccion {
                    marco(s, cell: cell, color: .white)
                }
                ForEach(game.pista, id: \.self) { p in
                    marco(p, cell: cell, color: parpadeo ? Arcade.yellow : .clear)
                }
                if let banner = game.banner {
                    PuzzleBanner(text: banner, symbol: "sparkles")
                        .frame(width: side, height: side)
                        .zIndex(10)
                }
            }
            .frame(width: side, height: side)
            .clipped()
            .overlay(Rectangle().strokeBorder(Arcade.magenta, lineWidth: 4))
            .estallidos(game.fx)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !arrastreUsado else { return }
                        let dx = value.translation.width, dy = value.translation.height
                        guard max(abs(dx), abs(dy)) > cell * 0.4, let p = casilla(value.startLocation, cell: cell) else { return }
                        arrastreUsado = true
                        if abs(dx) > abs(dy) {
                            game.deslizar(desde: p, dr: 0, dc: dx > 0 ? 1 : -1)
                        } else {
                            game.deslizar(desde: p, dr: dy > 0 ? 1 : -1, dc: 0)
                        }
                    }
                    .onEnded { value in
                        defer { arrastreUsado = false }
                        guard !arrastreUsado, let p = casilla(value.location, cell: cell) else { return }
                        game.tocar(p)
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tablero de Trío Pixel. Puntos \(game.puntos). Quedan \(game.jugadas) jugadas.")
        }
        .onAppear {
            withAnimation(.linear(duration: 0.25).repeatForever()) { parpadeo = true }
        }
    }

    private struct Ficha: Identifiable {
        let pieza: TrioPixelPieza
        let pos: TrioPixelPos
        var id: Int { pieza.id }
    }

    private func piezas(_ t: TrioPixelTablero) -> [Ficha] {
        TrioPixelTablero.todas.compactMap { p in t[p].map { Ficha(pieza: $0, pos: p) } }
    }

    private func casilla(_ punto: CGPoint, cell: CGFloat) -> TrioPixelPos? {
        guard cell > 0 else { return nil }
        let p = TrioPixelPos(r: Int(punto.y / cell), c: Int(punto.x / cell))
        return punto.x >= 0 && punto.y >= 0 && TrioPixelTablero.dentro(p) ? p : nil
    }

    private func marco(_ p: TrioPixelPos, cell: CGFloat, color: Color) -> some View {
        Rectangle()
            .strokeBorder(color, lineWidth: 3)
            .frame(width: cell, height: cell)
            .offset(x: CGFloat(p.c) * cell, y: CGFloat(p.r) * cell)
            .allowsHitTesting(false)
    }
}

/// Una ficha dibujada en píxeles: cada color tiene su propia forma (se distinguen sin ver el color).
struct TrioPixelPiezaView: View {
    let pieza: TrioPixelPieza
    let size: CGFloat

    static let colores: [Color] = [Arcade.red, Arcade.orange, Arcade.yellow, Arcade.green, Arcade.cyan, Arcade.magenta]

    static func color(_ tipo: Int) -> Color {
        tipo >= 0 && tipo < colores.count ? colores[tipo] : .white
    }

    static let formas: [[String]] = [
        // Corazón
        [".XX.XX.", "XXXXXXX", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."],
        // Rombo
        ["...X...", "..XXX..", ".XXXXX.", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."],
        // Estrella
        ["...X...", "..XXX..", "XXXXXXX", ".XXXXX.", "..XXX..", ".XX.XX.", "XX...XX"],
        // Cuadro
        [".XXXXX.", "XXXXXXX", "XX...XX", "XX...XX", "XX...XX", "XXXXXXX", ".XXXXX."],
        // Cruz
        ["..XXX..", "..XXX..", "XXXXXXX", "XXXXXXX", "XXXXXXX", "..XXX..", "..XXX.."],
        // Triángulo
        ["...X...", "..XXX..", "..XXX..", ".XXXXX.", ".XXXXX.", "XXXXXXX", "XXXXXXX"],
    ]

    static let prisma = ["..XXX..", ".XXXXX.", "XXXXXXX", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX.."]

    var body: some View {
        Canvas { ctx, s in
            let px = s.width / 9 // 7 píxeles y un margen de 1 a cada lado
            let forma = pieza.especial == .prisma ? Self.prisma : Self.formas[max(0, pieza.tipo) % Self.formas.count]
            for (r, fila) in forma.enumerated() {
                for (c, ch) in fila.enumerated() where ch == "X" {
                    let color = pieza.especial == .prisma ? Self.colores[(r + c) % Self.colores.count] : Self.color(pieza.tipo)
                    ctx.fill(Path(CGRect(x: CGFloat(c + 1) * px, y: CGFloat(r + 1) * px, width: px, height: px)), with: .color(color))
                }
            }
            switch pieza.especial {
            case .rayoH:
                ctx.fill(Path(CGRect(x: 0, y: px * 4, width: s.width, height: px)), with: .color(.white))
            case .rayoV:
                ctx.fill(Path(CGRect(x: px * 4, y: 0, width: px, height: s.height)), with: .color(.white))
            case .bomba:
                ctx.stroke(Path(CGRect(x: px * 0.5, y: px * 0.5, width: s.width - px, height: s.height - px)), with: .color(.white), lineWidth: px)
                ctx.fill(Path(CGRect(x: px * 4, y: px * 4, width: px, height: px)), with: .color(.black))
            case .prisma, nil:
                break
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
