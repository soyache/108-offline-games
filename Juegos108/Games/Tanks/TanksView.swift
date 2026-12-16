import SwiftUI

/// Estado de una partida de Tanques.
@MainActor
@Observable
final class TanksGame {
    enum Phase: Equatable {
        case aiming
        case flying
        case exploding
        case over
    }

    let session: GameSession
    private(set) var world: TanksWorld
    private(set) var current: Int
    private(set) var phase: Phase = .aiming
    var angle: [Double]
    var power: [Double] = [62, 62]
    /// Disparo en vuelo y cuándo salió (la vista lo anima con el reloj).
    private(set) var shot: TanksShot?
    private(set) var shotStart = Date.distantPast
    private(set) var shotAnimDuration: Double = 1
    /// Último tiro de cada jugador, como guía tenue.
    private(set) var lastShot: [TanksShot?] = [nil, nil]
    private(set) var explosion: (point: CGPoint, start: Date)?
    private(set) var lastDamage: [Int] = [0, 0]
    private(set) var turnCount = 0
    @ObservationIgnored private var rng = SystemRandomNumberGenerator()

    static let explosionDuration = 0.7

    /// Tierra y chispas que vuelan al explotar (coordenadas de pantalla; las crea quien dibuja).
    @ObservationIgnored let fx = Chispas()
    @ObservationIgnored var sparkedAt: Date?

    init(session: GameSession) {
        self.session = session
        var g = SystemRandomNumberGenerator()
        let w = TanksWorld.random(using: &g)
        self.world = w
        self.current = session.startingPlayerIndex
        self.angle = [50, 130]
    }

    var isHumanTurn: Bool { phase == .aiming && session.players[current].isHuman }

    func start() { runBotIfNeeded() }

    func nudge(angle delta: Double) {
        guard isHumanTurn else { return }
        angle[current] = min(180, max(0, angle[current] + delta))
        Haptics.selection()
        Sonido.play(.seleccion)
    }

    func nudge(power delta: Double) {
        guard isHumanTurn else { return }
        power[current] = min(100, max(5, power[current] + delta))
        Haptics.selection()
        Sonido.play(.seleccion, notas: 4)
    }

    /// Apuntar arrastrando desde el tanque (en coordenadas del mundo).
    func aim(toward p: CGPoint) {
        guard isHumanTurn else { return }
        let c = world.tankPosition(current)
        let dx = p.x - c.x, dy = p.y - c.y
        guard hypot(dx, dy) > 8 else { return }
        var a = atan2(dy, dx) * 180 / .pi
        if a < 0 { a = dx >= 0 ? 0 : 180 }
        angle[current] = Double(a).rounded()
        power[current] = min(100, max(5, Double(hypot(dx, dy) / 3.2).rounded()))
    }

    func fire() {
        guard isHumanTurn else { return }
        launch(angle: angle[current], power: power[current])
    }

    private func launch(angle a: Double, power p: Double) {
        let s = TanksPhysics.simulate(world: world, shooter: current, angle: a, power: p)
        shot = s
        shotStart = .now
        shotAnimDuration = min(3.2, max(0.5, s.duration / 1.7))
        phase = .flying
        Haptics.thud()
        Sonido.play(.canon)
        Impacto.golpe(.leve)
        Task {
            guard await session.wait(.seconds(shotAnimDuration)) else { return }
            impact(s)
        }
    }

    private func impact(_ s: TanksShot) {
        lastShot[current] = s
        lastDamage = TanksPhysics.apply(s, to: &world)
        if let p = s.impactPoint {
            explosion = (p, .now)
            phase = .exploding
            if lastDamage.contains(where: { $0 > 0 }) {
                Haptics.thud()
                Sonido.play(.explosionGrande)
                Impacto.golpe(.fuerte, color: Arcade.red)
            } else {
                Haptics.hit()
                Sonido.play(.explosion)
                Impacto.golpe(.medio)
            }
        }
        shot = nil
        Task {
            guard await session.wait(.seconds(s.impactPoint == nil ? 0.3 : Self.explosionDuration + 0.4)) else { return }
            explosion = nil
            nextTurn()
        }
    }

    private func nextTurn() {
        let dead = world.hp.indices.filter { world.hp[$0] <= 0 }
        if !dead.isEmpty {
            phase = .over
            if dead.count == 2 {
                session.finishDraw(scores: world.hp)
            } else {
                session.finish(winner: 1 - dead[0], scores: world.hp)
            }
            return
        }
        turnCount += 1
        world.wind = TanksWorld.randomWind(using: &rng)
        current = 1 - current
        phase = .aiming
        runBotIfNeeded()
    }

    private func runBotIfNeeded() {
        guard phase == .aiming, let difficulty = session.players[current].botDifficulty else { return }
        let w = world, me = current
        Task {
            let aim = await Task.detached(priority: .userInitiated) {
                var g = SystemRandomNumberGenerator()
                return TanksAI.aim(world: w, shooter: me, difficulty: difficulty, using: &g)
            }.value
            guard await session.wait(.milliseconds(500)) else { return }
            guard phase == .aiming, current == me else { return }
            // Mueve el cañón poco a poco para que se vea "apuntando".
            let steps = 14
            let a0 = angle[me], p0 = power[me]
            for k in 1...steps {
                let t = Double(k) / Double(steps)
                angle[me] = a0 + (aim.angle - a0) * t
                power[me] = p0 + (aim.power - p0) * t
                guard await session.wait(.milliseconds(40)) else { return }
            }
            guard await session.wait(.milliseconds(250)) else { return }
            guard phase == .aiming, current == me else { return }
            launch(angle: aim.angle, power: aim.power)
        }
    }

    var message: String {
        let p = session.players[current]
        switch phase {
        case .aiming: return p.isBot ? "\(p.name) está apuntando…" : "Turno de \(p.name)"
        case .flying: return "¡Fuego!"
        case .exploding:
            let other = 1 - current
            if lastDamage[other] > 0 { return "¡Impacto! −\(lastDamage[other])" }
            if lastDamage[current] > 0 { return "¡Se dio a sí mismo! −\(lastDamage[current])" }
            return "Falló"
        case .over: return "Fin de la batalla"
        }
    }
}

struct TanksView: View {
    let session: GameSession
    @State private var game: TanksGame
    @Environment(\.barraLateral) private var barraLateral

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: TanksGame(session: session))
    }

    var body: some View {
        GeometryReader { proxy in
            // Duo cerrado y acostado: el campo a todo lo ancho, marcador arriba y controles abajo.
            if proxy.foldFrame == nil, proxy.size.width > proxy.size.height * 1.15, proxy.size.height < 560 {
                VStack(spacing: 8) {
                    TanksStrip(game: game)
                        .frame(height: 44)
                        .padding(.leading, barraLateral ? 10 : 62)
                        .padding(.trailing, 10)
                    battlefield
                        .padding(.horizontal, 10)
                    TanksControls(game: game, compact: true)
                }
                .padding(.top, 4)
                .padding(.bottom, 6)
            } else if proxy.foldFrame == nil, proxy.size.width < 500 {
                // Teléfono en vertical: marcador en un renglón para que el campo no quede chico.
                VStack(spacing: 10) {
                    TanksStrip(game: game, showsMessage: false)
                        .frame(height: 44)
                        .padding(.leading, barraLateral ? 10 : 62)
                        .padding(.trailing, 10)
                    Text(game.message)
                        .font(Arcade.font(17))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                    battlefield
                        .padding(.horizontal, 10)
                    TanksControls(game: game)
                }
                .padding(.top, 4)
                .padding(.bottom, 8)
            } else {
                // 0.56: en vertical los controles necesitan más de la mitad; con menos se desbordaban.
                FoldAwareSplit(secondaryFraction: 0.56) {
                    battlefield
                        .padding(10)
                } secondary: {
                    VStack(spacing: 10) {
                        DuelHUD(
                            session: session,
                            activeIndex: game.phase == .over ? nil : game.current,
                            detail: { "\(game.world.hp[$0])" },
                            caption: { _ in "Vida" },
                            message: game.message
                        )
                        TanksControls(game: game)
                    }
                    .dejaEspacioSalir()
                    .padding(.bottom, 8)
                }
            }
        }
        .giraHacia(game.current, en: session)
        .onAppear { game.start() }
    }

    private var battlefield: some View {
        TanksBattlefield(game: game)
            .arcadeFrame(Arcade.blue, lineWidth: 4)
    }
}

/// Marcador en un renglón: vida de cada quien a los lados y el aviso al centro.
private struct TanksStrip: View {
    let game: TanksGame
    var showsMessage = true

    var body: some View {
        HStack(spacing: 10) {
            side(0)
            Text(showsMessage ? game.message : "VS")
                .font(Arcade.font(17))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            side(1)
        }
    }

    private func side(_ i: Int) -> some View {
        let p = game.session.players[i]
        let active = game.phase != .over && game.current == i
        return HStack(spacing: 8) {
            PlayerAvatar(player: p, size: 28)
            Text("\(game.world.hp[i])")
                .font(Arcade.font(20))
                .foregroundStyle(p.color)
                .frame(minWidth: 36)
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .arcadeFrame(active ? p.color : Arcade.darkGray, lineWidth: active ? 4 : 2)
        .accessibilityElement()
        .accessibilityLabel("\(p.name), vida \(game.world.hp[i])")
    }
}

// MARK: - Controles

private struct TanksControls: View {
    @Bindable var game: TanksGame
    /// Todo en dos renglones, con el botón al lado.
    var compact = false

    var body: some View {
        let i = game.current
        let color = game.session.players[i].color
        let angle = row(title: "Ángulo", value: "\(Int(game.angle[i].rounded()))°", minus: { game.nudge(angle: -1) }, plus: { game.nudge(angle: 1) }) {
            ArcadeSlider(value: $game.angle[i], range: 0...180, color: color)
        }
        let power = row(title: "Potencia", value: "\(Int(game.power[i].rounded()))", minus: { game.nudge(power: -1) }, plus: { game.nudge(power: 1) }) {
            ArcadeSlider(value: $game.power[i], range: 5...100, color: color)
        }
        let fire = Button { game.fire() } label: { ArcadeLabel("¡Fuego!", systemImage: "flame.fill") }
            .buttonStyle(PrimaryButtonStyle(color: color))
        Group {
            if compact {
                HStack(spacing: 14) {
                    VStack(spacing: 6) { angle; power }
                    VStack(spacing: 6) { windBadge; fire }.frame(width: 170)
                }
            } else {
                VStack(spacing: 10) {
                    HStack { windBadge; Spacer(minLength: 0) }
                    angle
                    power
                    fire
                }
            }
        }
        .tint(color)
        .padding(.horizontal, 16)
        .disabled(!game.isHumanTurn)
        .opacity(game.isHumanTurn ? 1 : 0.45)
        .animation(.easeInOut(duration: 0.2), value: game.isHumanTurn)
        .frame(maxWidth: compact ? .infinity : 520)
    }

    private var windBadge: some View {
        let w = game.world.wind
        return HStack(spacing: 6) {
            ArcadeSymbol(systemName: "wind")
            if w == 0 {
                Text("Sin viento")
            } else {
                ArcadeSymbol(systemName: w > 0 ? "arrow.right" : "arrow.left")
                Text("\(Int(abs(w)))")
            }
        }
        .font(Arcade.font(13))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .arcadeFrame(Arcade.cyan)
        .accessibilityLabel(w == 0 ? "Sin viento" : "Viento \(Int(abs(w))) hacia la \(w > 0 ? "derecha" : "izquierda")")
    }

    private func row<S: View>(title: String, value: String, minus: @escaping () -> Void, plus: @escaping () -> Void, @ViewBuilder slider: () -> S) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(Arcade.font(13))
                    .foregroundStyle(Theme.secondaryText)
                Text(value)
                    .font(Arcade.font(17))
                    .foregroundStyle(.white)
            }
            .frame(width: 70, alignment: .leading)
            stepButton("minus", action: minus)
            slider()
            stepButton("plus", action: plus)
        }
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ArcadeSymbol(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .arcadeFrame(.white)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Campo de batalla

private struct TanksBattlefield: View {
    let game: TanksGame

    var body: some View {
        GeometryReader { proxy in
            let map = TanksScreenMap(size: proxy.size)
            TimelineView(.animation(minimumInterval: nil, paused: !(game.phase == .flying || game.phase == .exploding))) { timeline in
                Canvas { ctx, size in
                    draw(ctx, size: size, map: TanksScreenMap(size: size), now: timeline.date)
                }
                .pixelated(3)
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in game.aim(toward: map.toWorld(value.location)) }
            )
        }
        .accessibilityElement()
        .accessibilityLabel("Campo de batalla. Vida: \(game.session.players[0].name) \(game.world.hp[0]), \(game.session.players[1].name) \(game.world.hp[1])")
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize, map: TanksScreenMap, now: Date) {
        let world = game.world
        // Cielo
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
        // Estrellas y luna fijas
        for k in 0..<28 {
            let x = CGFloat((k * 137) % 997) / 997 * size.width
            let y = CGFloat((k * 61) % 383) / 383 * size.height * 0.4
            let r: CGFloat = 2
            ctx.fill(Path( CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white))
        }
        let moon = CGPoint(x: size.width * 0.82, y: size.height * 0.16)
        let mr = min(size.width, size.height) * 0.06
        ctx.fill(Path(ellipseIn: CGRect(x: moon.x - mr, y: moon.y - mr, width: mr * 2, height: mr * 2)), with: .color(Arcade.yellow))

        // Montañas lejanas
        var far = Path()
        far.move(to: CGPoint(x: 0, y: size.height))
        for k in 0...20 {
            let x = size.width * CGFloat(k) / 20
            let y = size.height * (0.55 - 0.12 * abs(sin(CGFloat(k) * 1.3)) - 0.06 * sin(CGFloat(k) * 0.7))
            far.addLine(to: CGPoint(x: x, y: y))
        }
        far.addLine(to: CGPoint(x: size.width, y: size.height))
        ctx.fill(far, with: .color(Arcade.darkBlue))

        // Terreno
        var ground = Path()
        ground.move(to: CGPoint(x: 0, y: size.height))
        ground.addLine(to: CGPoint(x: 0, y: map.toScreen(CGPoint(x: 0, y: world.heights[0])).y))
        for i in 0...TanksWorld.columns {
            ground.addLine(to: map.toScreen(CGPoint(x: CGFloat(i) * TanksWorld.columnWidth, y: world.heights[i])))
        }
        ground.addLine(to: CGPoint(x: size.width, y: map.toScreen(CGPoint(x: TanksWorld.width, y: world.heights[TanksWorld.columns])).y))
        ground.addLine(to: CGPoint(x: size.width, y: size.height))
        ground.closeSubpath()
        ctx.fill(ground, with: .color(Arcade.darkGreen))
        var edge = Path()
        for i in 0...TanksWorld.columns {
            let p = map.toScreen(CGPoint(x: CGFloat(i) * TanksWorld.columnWidth, y: world.heights[i]))
            if i == 0 { edge.move(to: CGPoint(x: 0, y: p.y)) }
            edge.addLine(to: p)
            if i == TanksWorld.columns { edge.addLine(to: CGPoint(x: size.width, y: p.y)) }
        }
        ctx.stroke(edge, with: .color(Arcade.green), lineWidth: max(6, 5 * map.scale))

        // Tiro anterior (guía tenue)
        for i in 0..<2 {
            guard let s = game.lastShot[i], s.points.count > 1 else { continue }
            var path = Path()
            path.addLines(s.points.map(map.toScreen))
            ctx.stroke(path, with: .color(game.session.players[i].color.opacity(0.6)), style: StrokeStyle(lineWidth: 3, dash: [3, 9]))
        }

        // Tanques
        for i in 0..<2 { drawTank(ctx, i, map: map) }

        // Proyectil en vuelo
        if let s = game.shot, game.phase == .flying {
            let t = min(1, max(0, now.timeIntervalSince(game.shotStart) / game.shotAnimDuration))
            let n = max(1, Int(Double(s.points.count - 1) * t))
            let head = map.toScreen(s.points[n])
            var trail = Path()
            trail.addLines(s.points[max(0, n - 30)...n].map(map.toScreen))
            ctx.stroke(trail, with: .color(Arcade.orange), style: StrokeStyle(lineWidth: 3, lineCap: .square))
            let r = max(4, 5 * map.scale)
            ctx.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: head.x - r, y: head.y - r, width: r * 2, height: r * 2)), with: .color(Arcade.yellow))
            }
        }

        // Explosión
        if let e = game.explosion {
            let t = min(1, max(0, now.timeIntervalSince(e.start) / TanksGame.explosionDuration))
            let c = map.toScreen(e.point)
            let r = TanksWorld.blastRadius * map.scale * CGFloat(0.4 + 0.9 * t)
            func ring(_ k: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: c.x - r * k, y: c.y - r * k, width: r * 2 * k, height: r * 2 * k))
            }
            ctx.fill(ring(1), with: .color(Arcade.red))
            ctx.fill(ring(0.7), with: .color(Arcade.yellow))
            ctx.fill(ring(0.35), with: .color(.white))
            if game.sparkedAt != e.start {
                game.sparkedAt = e.start
                game.fx.limpia()
                // Todo sale hacia arriba y cae por su peso.
                game.fx.estallido(en: c, color: Arcade.orange, cantidad: 34, velocidad: 330, lado: 6, vida: 1, gravedad: 620, direccion: -.pi / 2, apertura: .pi * 0.9)
                game.fx.estallido(en: c, color: Arcade.green, cantidad: 26, velocidad: 260, lado: 7, vida: 1, gravedad: 620, direccion: -.pi / 2, apertura: .pi * 1.1)
            }
            game.fx.avanza(hasta: now)
            game.fx.dibuja(ctx)
        }
    }

    private func drawTank(_ ctx: GraphicsContext, _ i: Int, map: TanksScreenMap) {
        let world = game.world
        let player = game.session.players[i]
        let alive = world.hp[i] > 0
        let center = map.toScreen(world.tankPosition(i))
        let s = map.scale
        // En pantallas chicas el dibujo no baja de un tamaño que se distinga.
        let r = max(15, TanksWorld.tankRadius * s)
        let color = alive ? player.color : .gray

        // Cañón
        let a = game.angle[i] * .pi / 180
        let base = CGPoint(x: center.x, y: center.y - r * 0.3)
        let tip = CGPoint(x: base.x + cos(a) * r * 1.6, y: base.y - sin(a) * r * 1.6)
        var barrel = Path()
        barrel.move(to: base); barrel.addLine(to: tip)
        ctx.stroke(barrel, with: .color(.white), style: StrokeStyle(lineWidth: max(3, r * 0.32), lineCap: .square))
        // Torreta
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.55, y: center.y - r * 0.85, width: r * 1.1, height: r * 1.1)), with: .color(color))
        // Cuerpo y orugas
        let body = CGRect(x: center.x - r, y: center.y - r * 0.35, width: r * 2, height: r * 0.7)
        ctx.fill(Path(body), with: .color(color))
        let tracks = CGRect(x: center.x - r * 1.1, y: center.y + r * 0.2, width: r * 2.2, height: r * 0.45)
        ctx.fill(Path(tracks), with: .color(Arcade.gray))
        for k in 0..<4 {
            let wx = tracks.minX + tracks.width * (CGFloat(k) + 0.5) / 4
            let wr = r * 0.13
            ctx.fill(Path(ellipseIn: CGRect(x: wx - wr, y: tracks.midY - wr, width: wr * 2, height: wr * 2)), with: .color(.black))
        }
        // Turno: flecha arriba del tanque
        if i == game.current && game.phase == .aiming {
            var arrow = Path()
            let top = center.y - r * 2.6
            arrow.move(to: CGPoint(x: center.x - r * 0.4, y: top))
            arrow.addLine(to: CGPoint(x: center.x + r * 0.4, y: top))
            arrow.addLine(to: CGPoint(x: center.x, y: top + r * 0.5))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(player.color))
        }
        // Barra de vida
        let barW = r * 2.4, barH = max(6, r * 0.25)
        let bar = CGRect(x: center.x - barW / 2, y: center.y - r * 1.6, width: barW, height: barH)
        ctx.fill(Path(bar), with: .color(.white))
        let frac = CGFloat(world.hp[i]) / CGFloat(TanksWorld.maxHP)
        let hpColor: Color = frac > 0.5 ? Arcade.green : (frac > 0.25 ? Arcade.yellow : Arcade.red)
        ctx.fill(Path(CGRect(x: bar.minX, y: bar.minY, width: bar.width * frac, height: barH)), with: .color(hpColor))
    }
}

/// Conversión mundo ↔ pantalla: el mundo cabe completo, centrado y apoyado abajo.
struct TanksScreenMap {
    let size: CGSize
    var scale: CGFloat { min(size.width / TanksWorld.width, size.height / TanksWorld.height) }
    private var offsetX: CGFloat { (size.width - TanksWorld.width * scale) / 2 }

    func toScreen(_ p: CGPoint) -> CGPoint {
        CGPoint(x: offsetX + p.x * scale, y: size.height - p.y * scale)
    }

    func toWorld(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - offsetX) / scale, y: (size.height - p.y) / scale)
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.medium))]
    return GameHostView(session: GameSession(definition: TanksModule.definition, players: players, store: nil))
}
