import SwiftUI

/// Estado de una ronda de Batalla naval.
@MainActor
@Observable
final class BattleshipGame {
    enum Phase: Equatable {
        /// Un humano acomoda su flota.
        case placing(Int)
        case battle
        case over
    }

    let session: GameSession
    /// `grids[i]` es el mar del jugador `i` (sus barcos y los disparos que recibió).
    private(set) var grids: [BattleshipGrid]
    private(set) var phase: Phase
    private(set) var current: Int
    /// Jugador que está mirando la pantalla (cuyo mar propio se muestra).
    private(set) var viewer: Int
    /// Cortina "pasa el teléfono a…" (solo entre dos personas).
    private(set) var curtainFor: Int?
    private(set) var lastShot: (cell: Int, result: BattleshipShot)?
    private(set) var isResolving = false
    private var pendingPlacement: [Int]

    init(session: GameSession) {
        self.session = session
        // Cada persona acomoda su flota; la de la computadora va al azar.
        self.grids = session.players.map { $0.isHuman ? .formation() : .random() }
        let first = session.startingPlayerIndex
        self.current = first
        let order = [first, 1 - first]
        let humans = order.filter { session.players[$0].isHuman }
        self.pendingPlacement = humans
        self.viewer = humans.first ?? first
        if let firstHuman = humans.first {
            phase = .placing(firstHuman)
            pendingPlacement.removeFirst()
            curtainFor = humans.count == 2 ? firstHuman : nil
        } else {
            phase = .battle
        }
    }

    var bothHuman: Bool { session.players.allSatisfy(\.isHuman) }
    var currentIsBot: Bool { session.players[current].isBot }
    /// Mar al que dispara quien mira.
    var targetIndex: Int { 1 - viewer }

    /// Estallidos de cada mar (el de `players[i]`).
    @ObservationIgnored let fx = [FxTablero(), FxTablero()]

    func start() { scheduleBotIfNeeded() }

    // MARK: Colocación

    /// Los barcos que se tocan se marcan en rojo y no dejan empezar.
    var canConfirm: Bool {
        guard case .placing(let p) = phase else { return false }
        return grids[p].crowded.isEmpty
    }

    func move(_ ship: Int, to cells: [Int]) {
        guard case .placing(let p) = phase, cells != grids[p].ships[ship].cells else { return }
        grids[p].place(ship, at: cells)
        land(ship, in: p)
    }

    /// Gira el barco sobre la casilla que tocaron.
    func rotate(_ ship: Int, around cell: Int) {
        guard case .placing(let p) = phase else { return }
        grids[p].place(ship, at: grids[p].rotated(ship, around: cell))
        land(ship, in: p)
    }

    private func land(_ ship: Int, in p: Int) {
        if !grids[p].crowded.contains(ship) {
            Haptics.hit()
            Sonido.play(.ficha)
        } else {
            Haptics.error()
            Sonido.play(.error)
        }
    }

    func confirmPlacement() {
        guard canConfirm else { return }
        Haptics.hit()
        Sonido.play(.ficha)
        if let next = pendingPlacement.first {
            pendingPlacement.removeFirst()
            phase = .placing(next)
            viewer = next
            curtainFor = next
        } else {
            phase = .battle
            viewer = bothHuman ? current : viewer
            curtainFor = bothHuman ? current : nil
            scheduleBotIfNeeded()
        }
    }

    func liftCurtain() {
        guard let p = curtainFor else { return }
        viewer = p
        curtainFor = nil
        Haptics.tap()
    }

    // MARK: Batalla

    func tap(_ cell: Int) {
        guard phase == .battle, curtainFor == nil, !isResolving, !currentIsBot, viewer == current else { return }
        guard !grids[1 - current].shots.contains(cell) else { Haptics.error(); Sonido.play(.error); return }
        fire(at: cell)
    }

    private func splash(_ cell: Int, on target: Int, color: Color, count: Int) {
        fx[target].lanza(casilla: cell, columnas: BattleshipGrid.size, filas: BattleshipGrid.size, color: color, cantidad: count, alcance: 0.13)
    }

    private func fire(at cell: Int) {
        let target = 1 - current
        guard let result = grids[target].fire(at: cell) else { return }
        lastShot = (cell, result)
        switch result {
        case .miss:
            Haptics.tap()
            Sonido.play(.agua)
            splash(cell, on: target, color: Arcade.cyan, count: 12)
        case .hit:
            Haptics.hit()
            Sonido.play(.explosion)
            Impacto.golpe(.medio)
            splash(cell, on: target, color: Arcade.orange, count: 26)
        case .sunk:
            Haptics.thud()
            Sonido.play(.explosionGrande)
            Impacto.golpe(.fuerte, color: Arcade.red)
            // Revienta el barco completo.
            if let i = grids[target].shipIndex(at: cell) {
                for c in grids[target].ships[i].cells { splash(c, on: target, color: Arcade.red, count: 20) }
            }
        }
        if grids[target].allSunk {
            phase = .over
            let winner = current
            let scores = grids.map(\.shipsAfloat)
            Task {
                guard await session.wait(.milliseconds(1400)) else { return }
                session.finish(winner: winner, scores: scores)
            }
            return
        }
        isResolving = true
        Task {
            guard await session.wait(.milliseconds(currentIsBot ? 900 : 1100)) else { return }
            isResolving = false
            guard phase == .battle else { return }
            current = 1 - current
            lastShot = nil
            if bothHuman {
                curtainFor = current
            }
            scheduleBotIfNeeded()
        }
    }

    private func scheduleBotIfNeeded() {
        guard phase == .battle, let difficulty = session.players[current].botDifficulty else { return }
        let me = current
        let target = grids[1 - me]
        Task {
            guard await session.wait(.milliseconds(Int.random(in: 600...900))) else { return }
            guard phase == .battle, current == me, !isResolving,
                  let cell = BattleshipAI.target(on: target, difficulty: difficulty) else { return }
            fire(at: cell)
        }
    }
}

struct BattleshipView: View {
    let session: GameSession
    @State private var game: BattleshipGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: BattleshipGame(session: session))
    }

    var body: some View {
        ZStack {
            FoldAwareSplit {
                Group {
                    if case .placing(let p) = game.phase {
                        BattleshipPlacementView(game: game, player: p)
                    } else {
                        BattleshipBattleView(game: game)
                    }
                }
                .padding(14)
            } secondary: {
                DuelHUD(
                    session: session,
                    activeIndex: game.phase == .battle ? game.current : nil,
                    detail: { "\(game.grids[$0].shipsAfloat)" },
                    caption: { _ in "barcos a flote" },
                    message: message
                )
                .dejaEspacioSalir()
            }

            if let p = game.curtainFor {
                BattleshipCurtain(player: session.players[p], placing: game.phase != .battle) {
                    withAnimation(.linear(duration: 0.14)) { game.liftCurtain() }
                }
                // Entra de golpe: si apareciera poco a poco se vería la flota del otro.
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
                .zIndex(5)
            }
        }
        .animation(.linear(duration: 0.14), value: game.curtainFor)
        .onAppear { game.start() }
    }

    private var message: String {
        switch game.phase {
        case .placing(let p):
            return game.canConfirm ? "\(session.players[p].name), acomoda tu flota" : "Los barcos no se pueden tocar"
        case .over:
            return "¡\(session.players[game.current].name) hundió toda la flota!"
        case .battle:
            if let shot = game.lastShot {
                switch shot.result {
                case .miss: return "Agua"
                case .hit: return "¡Tocado!"
                case .sunk(let length): return "¡Hundido! Barco de \(length)"
                }
            }
            let p = session.players[game.current]
            return p.isBot ? "\(p.name) apunta…" : "\(p.name): dispara al mar rival"
        }
    }
}

// MARK: - Pantallas

struct BattleshipPlacementView: View {
    let game: BattleshipGame
    let player: Int
    @Environment(\.barraLateral) private var barraLateral

    private var ready: AccionBarra {
        AccionBarra(titulo: "¡Listo!", simbolo: "checkmark", color: Arcade.yellow, encendido: true, habilitado: game.canConfirm) {
            withAnimation(.linear(duration: 0.14)) { game.confirmPlacement() }
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Arrastra para mover · Toca para girar")
                .font(Arcade.font(13))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            BattleshipFleetEditor(game: game, player: player)
            if !barraLateral {
                Button(action: ready.accion) {
                    ArcadeLabel(ready.titulo, systemImage: ready.simbolo)
                }
                .buttonStyle(PrimaryButtonStyle(color: game.session.players[player].color))
                .disabled(!ready.habilitado)
                .opacity(ready.habilitado ? 1 : 0.4)
                .frame(maxWidth: 420)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .barraDuo(game.curtainFor == nil ? [ready] : [])
    }
}

/// El mar propio antes de la batalla: cada barco se arrastra con el dedo y se gira con un toque.
struct BattleshipFleetEditor: View {
    let game: BattleshipGame
    let player: Int
    @State private var lifted: BattleshipLift?
    /// Vuelve a `false` también si el sistema cancela el gesto.
    @GestureState private var isDragging = false

    private var grid: BattleshipGrid { game.grids[player] }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let cell = side / CGFloat(BattleshipGrid.size)
            BattleshipSeaView(
                grid: grid,
                color: game.session.players[player].color,
                revealShips: game.curtainFor == nil,
                lifted: lifted,
                crowded: game.curtainFor == nil ? grid.crowded.subtracting(lifted.map { [$0.ship] } ?? []) : [],
                label: "Tu flota",
                onTap: { tapped in
                    if let ship = nearestShip(to: tapped) { game.rotate(ship, around: tapped) }
                }
            )
            .frame(width: side, height: side)
            .gesture(drag(cell: cell))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: isDragging) { _, dragging in
            if !dragging { lifted = nil }
        }
    }

    private func drag(cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($isDragging) { _, dragging, _ in dragging = true }
            .onChanged { value in
                guard cell > 0 else { return }
                if lifted == nil {
                    let n = BattleshipGrid.size
                    let c = min(max(Int(value.startLocation.x / cell), 0), n - 1)
                    let r = min(max(Int(value.startLocation.y / cell), 0), n - 1)
                    guard let ship = nearestShip(to: r * n + c) else { return }
                    Haptics.tap()
                    Sonido.play(.seleccion)
                    lifted = BattleshipLift(ship: ship, offset: .zero, cells: grid.ships[ship].cells, fits: true)
                }
                guard var lift = lifted else { return }
                let cells = grid.shifted(
                    lift.ship,
                    rows: Int((value.translation.height / cell).rounded()),
                    columns: Int((value.translation.width / cell).rounded())
                )
                if cells != lift.cells { Haptics.selection() }
                lift.offset = value.translation
                lift.cells = cells
                lift.fits = grid.fits(lift.ship, at: cells)
                lifted = lift
            }
            .onEnded { _ in
                if let lift = lifted { game.move(lift.ship, to: lift.cells) }
                lifted = nil
            }
    }

    /// El barco de esa casilla o, como el dedo es gordo, el de una casilla vecina.
    private func nearestShip(to cell: Int) -> Int? {
        grid.shipIndex(at: cell)
            ?? BattleshipGrid.adjacent(to: cell).lazy.compactMap(grid.shipIndex).first
            ?? BattleshipGrid.neighborhood(of: cell).lazy.compactMap(grid.shipIndex).first
    }
}

/// Un barco en el dedo: cuánto se ha movido y dónde quedaría si lo sueltan.
struct BattleshipLift: Equatable {
    let ship: Int
    var offset: CGSize
    var cells: [Int]
    var fits: Bool
}

struct BattleshipBattleView: View {
    let game: BattleshipGame

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let wide = w > h * 1.25
            // Lados fijos: si no, el mar rival se quedaba con todo y tu flota desaparecía.
            let labels: CGFloat = 24
            let fleet = max(0, wide ? min(w * 0.36, h - labels) : min(w, (h - labels * 2 - 12) * (h < 520 ? 0.25 : 0.34)))
            let sea = max(0, wide ? min(w - fleet - 16, h - labels) : min(w, h - labels * 2 - 12 - fleet))
            let layout = wide
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 16))
                : AnyLayout(VStackLayout(alignment: .center, spacing: 12))
            layout {
                labeled("Mar de \(game.session.players[game.targetIndex].name)") {
                    BattleshipSeaView(
                        grid: game.grids[game.targetIndex],
                        color: game.session.players[game.viewer].color,
                        revealShips: game.phase == .over,
                        lastShot: game.current == game.viewer ? game.lastShot?.cell : nil,
                        fx: game.fx[game.targetIndex],
                        onTap: { game.tap($0) }
                    )
                }
                .frame(width: sea, height: sea + labels)
                labeled("Tu flota") {
                    BattleshipSeaView(
                        grid: game.grids[game.viewer],
                        color: game.session.players[game.viewer].color,
                        revealShips: true,
                        lastShot: game.current != game.viewer ? game.lastShot?.cell : nil,
                        fx: game.fx[game.viewer]
                    )
                }
                .frame(width: fleet, height: fleet + labels)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(Arcade.font(13))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
            content()
        }
    }
}

/// Un mar de 10×10 dibujado con Canvas. Muestra disparos, tocados y (opcional) los barcos.
struct BattleshipSeaView: View {
    let grid: BattleshipGrid
    let color: Color
    var revealShips: Bool
    var lastShot: Int? = nil
    var fx = FxTablero()
    /// Barco que se está arrastrando (solo al acomodar la flota).
    var lifted: BattleshipLift? = nil
    /// Barcos mal puestos, en rojo.
    var crowded: Set<Int> = []
    var label: String? = nil
    var onTap: ((Int) -> Void)? = nil

    private let n = BattleshipGrid.size

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let cell = side / CGFloat(n)
            Canvas { ctx, _ in
                drawLines(&ctx, cell: cell)
            }
            .frame(width: side, height: side)
            // En el mapa chico las líneas gruesas tapaban el agua.
            .pixelated(cell < 24 ? 1 : 3)
            .clipped()
            // Los barcos y los disparos ya son de píxeles: van nítidos encima.
            .overlay {
                Canvas { ctx, _ in
                    drawShips(&ctx, cell: cell)
                    drawShots(&ctx, cell: cell)
                }
            }
            .frame(width: side, height: side)
            .allowsHitTesting(false)
            .background(Arcade.darkBlue)
            .overlay(Rectangle().strokeBorder(Arcade.cyan, lineWidth: 3))
            .estallidos(fx)
            .overlay {
                if let lastShot {
                    BattleshipSplash(isHit: grid.shipIndex(at: lastShot) != nil)
                        .frame(width: cell * 1.6, height: cell * 1.6)
                        .position(x: cell * (CGFloat(lastShot % n) + 0.5), y: cell * (CGFloat(lastShot / n) + 0.5))
                        .id(lastShot)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard let onTap else { return }
                let c = Int(location.x / cell), r = Int(location.y / cell)
                guard (0..<n).contains(c), (0..<n).contains(r) else { return }
                onTap(r * n + c)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .boardAccessibility("\(label ?? (onTap == nil ? "Tu flota" : "Mar rival")), \(grid.shipsAfloat) barcos a flote", rows: n, columns: n) { cell in
            if grid.shots.contains(cell) { return grid.shipIndex(at: cell) == nil ? "agua" : "tocado" }
            return revealShips && grid.shipIndex(at: cell) != nil ? "barco" : "sin disparar"
        } action: { onTap?($0) }
    }

    private func drawLines(_ ctx: inout GraphicsContext, cell: CGFloat) {
        var lines = Path()
        for i in 1..<n {
            let v = cell * CGFloat(i)
            lines.move(to: CGPoint(x: v, y: 0)); lines.addLine(to: CGPoint(x: v, y: cell * CGFloat(n)))
            lines.move(to: CGPoint(x: 0, y: v)); lines.addLine(to: CGPoint(x: cell * CGFloat(n), y: v))
        }
        ctx.stroke(lines, with: .color(Arcade.blue), lineWidth: cell < 24 ? 1 : 3)
    }

    private func rect(_ cells: [Int], cell: CGFloat) -> CGRect {
        let first = cells[0], last = cells[cells.count - 1]
        return CGRect(
            x: CGFloat(first % n) * cell, y: CGFloat(first / n) * cell,
            width: CGFloat(last % n - first % n + 1) * cell, height: CGFloat(last / n - first / n + 1) * cell
        )
    }

    /// Siempre los hundidos; todos si se revelan. El que está en el dedo va al final, encima de los demás.
    private func drawShips(_ ctx: inout GraphicsContext, cell: CGFloat) {
        for i in grid.ships.indices where (revealShips || grid.isSunk(i)) && i != lifted?.ship {
            let ship = grid.ships[i]
            if crowded.contains(i) { mark(&ctx, ship.cells, color: Arcade.red, cell: cell) }
            ctx.draw(BattleshipSprites.image(of: ship, index: i, color: color, sunk: grid.isSunk(i)), in: rect(ship.cells, cell: cell))
        }
        if let lifted, revealShips {
            let ship = grid.ships[lifted.ship]
            mark(&ctx, lifted.cells, color: lifted.fits ? Arcade.green : Arcade.red, cell: cell)
            let image = BattleshipSprites.image(of: ship, index: lifted.ship, color: color, sunk: false)
            ctx.draw(image, in: rect(ship.cells, cell: cell).offsetBy(dx: lifted.offset.width, dy: lifted.offset.height))
        }
    }

    private func mark(_ ctx: inout GraphicsContext, _ cells: [Int], color: Color, cell: CGFloat) {
        let area = Path(rect(cells, cell: cell))
        ctx.fill(area, with: .color(color.opacity(0.45)))
        ctx.stroke(area, with: .color(color), lineWidth: 3)
    }

    private func drawShots(_ ctx: inout GraphicsContext, cell: CGFloat) {
        let fire = Image(uiImage: PixelSpriteCache.image(rows: BattleshipSprites.fuego, tint: .white)).interpolation(.none)
        for shot in grid.shots {
            let square = CGRect(x: CGFloat(shot % n) * cell, y: CGFloat(shot / n) * cell, width: cell, height: cell)
            if let ship = grid.shipIndex(at: shot) {
                // Hundido: llama chica, para que se reconozca qué barco era.
                let margin = cell * (grid.isSunk(ship) ? 0.27 : 0.06)
                ctx.draw(fire, in: square.insetBy(dx: margin, dy: margin))
            } else {
                let r = max(3, cell * 0.13)
                ctx.fill(Path(CGRect(x: square.midX - r, y: square.midY - r, width: r * 2, height: r * 2)), with: .color(Arcade.cyan))
            }
        }
    }
}

/// Onda expansiva sobre el último disparo.
struct BattleshipSplash: View {
    let isHit: Bool
    @State private var grow = false

    var body: some View {
        Rectangle()
            .strokeBorder(isHit ? Arcade.yellow : .white, lineWidth: 4)
            .scaleEffect(grow ? 1 : 0.2)
            .opacity(grow ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 0.7)) { grow = true }
            }
    }
}

/// Pantalla para pasar el teléfono sin ver el mar del otro.
struct BattleshipCurtain: View {
    let player: Player
    let placing: Bool
    var onReveal: () -> Void

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
            VStack(spacing: 18) {
                PlayerAvatar(player: player, size: 84)
                Text("Pasa el teléfono a")
                    .font(Arcade.font(17))
                    .foregroundStyle(Theme.secondaryText)
                Text(player.name)
                    .font(Theme.titleFont(36))
                    .foregroundStyle(player.color)
                Text(placing ? "Acomoda tu flota sin que el otro mire." : "Es tu turno de disparar.")
                    .font(Arcade.font(13))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                Button("Soy \(player.name): mostrar", action: onReveal)
                    .buttonStyle(PrimaryButtonStyle(color: player.color))
                    .frame(maxWidth: 320)
                    .padding(.top, 8)
            }
            .padding(32)
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: BattleshipModule.definition, players: players, store: nil))
}
