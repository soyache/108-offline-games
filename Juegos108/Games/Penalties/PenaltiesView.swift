import SwiftUI

/// Estado de una tanda de penales.
@MainActor
@Observable
final class PenaltiesGame {
    enum Phase: Equatable {
        case choosing
        case kicking
        case result(PenaltyResult)
        case over
    }

    let session: GameSession
    private(set) var shootout: PenaltyShootout
    private(set) var phase: Phase = .choosing
    private(set) var shot: PenaltyZone?
    private(set) var dive: PenaltyZone?
    /// Historial para que el bot aprenda: tiros y lanzadas de cada jugador.
    private(set) var shotsBy: [[PenaltyZone]] = [[], []]
    private(set) var divesBy: [[PenaltyZone]] = [[], []]
    /// Para la animación de la escena (0 = antes del tiro, 1 = balón en el arco).
    private(set) var kickProgress: CGFloat = 0
    @ObservationIgnored private var rng = SystemRandomNumberGenerator()

    init(session: GameSession) {
        self.session = session
        let shootout = PenaltyShootout(firstKicker: session.startingPlayerIndex)
        self.shootout = shootout
        self.kicker = shootout.kicker
    }

    /// Quién patea el tiro que se ve en pantalla. No es `shootout.kicker`: ese pasa al
    /// siguiente en cuanto se anota, y durante el festejo los papeles deben seguir igual.
    private(set) var kicker: Int
    var keeper: Int { 1 - kicker }

    func start() { botsChoose() }

    /// Elección de un humano en su panel. Las zonas siempre vienen del punto de vista del pateador.
    func choose(_ zone: PenaltyZone, by player: Int) {
        guard phase == .choosing, session.players[player].isHuman else { return }
        if player == kicker, shot == nil {
            shot = zone
        } else if player == keeper, dive == nil {
            dive = zone
        } else { return }
        Haptics.tap()
        Sonido.play(.toque)
        resolveIfReady()
    }

    func hasChosen(_ player: Int) -> Bool {
        player == kicker ? shot != nil : dive != nil
    }

    private func botsChoose() {
        let k = kicker, g = keeper
        if let d = session.players[k].botDifficulty {
            let zone = PenaltyAI.shoot(difficulty: d, keeperDives: divesBy[g], using: &rng)
            schedule { [weak self] in
                guard let self, self.shot == nil else { return }
                self.shot = zone
            }
        }
        if let d = session.players[g].botDifficulty {
            let zone = PenaltyAI.dive(difficulty: d, shots: shotsBy[k], using: &rng)
            schedule { [weak self] in
                guard let self, self.dive == nil else { return }
                self.dive = zone
            }
        }
    }

    private func schedule(_ action: @escaping @MainActor () -> Void) {
        Task {
            guard await session.wait(.milliseconds(Int.random(in: 600...1200))) else { return }
            guard phase == .choosing else { return }
            action()
            resolveIfReady()
        }
    }

    private func resolveIfReady() {
        guard phase == .choosing, let shot, let dive else { return }
        let result = PenaltyRules.resolve(shot: shot, dive: dive, using: &rng)
        let k = kicker, g = keeper
        shotsBy[k].append(shot)
        divesBy[g].append(dive)
        phase = .kicking
        Haptics.hit()
        Sonido.play(.silbato)
        Task {
            guard await session.wait(.milliseconds(250)) else { return }
            Sonido.play(.patada)
            withAnimation(.easeOut(duration: 0.55)) { kickProgress = 1 }
            guard await session.wait(.milliseconds(650)) else { return }
            // Marcador y fase van en el mismo cambio: por separado, el panel del pateador no se actualizaba.
            withAnimation(.linear(duration: 0.14)) {
                shootout.record(goal: result.isGoal)
                phase = .result(result)
            }
            switch result {
            case .goal:
                Haptics.thud()
                Sonido.play(.gol)
                Impacto.golpe(.fuerte, color: session.players[k].color)
            case .saved:
                Haptics.hit()
                Sonido.play(.atajada)
                Impacto.golpe(.medio, color: session.players[g].color)
            case .missed:
                Haptics.selection()
                Sonido.play(.error)
            }
            guard await session.wait(.milliseconds(1500)) else { return }
            if let w = shootout.winner {
                phase = .over
                session.finish(winner: w, scores: shootout.goals)
                return
            }
            withAnimation(.linear(duration: 0.14)) {
                self.shot = nil
                self.dive = nil
                kickProgress = 0
                kicker = shootout.kicker
                phase = .choosing
            }
            botsChoose()
        }
    }
}

struct PenaltiesView: View {
    let session: GameSession
    @State private var game: PenaltiesGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: PenaltiesGame(session: session))
    }

    var body: some View {
        FaceOffLayout(sceneFraction: 0.32, wideSceneFraction: 0.42, entreDosPersonas: session.esEntreDosPersonas) { i in
            PenaltiesPanel(game: game, player: i)
        } scene: {
            PenaltiesScene(game: game)
        }
        .onAppear { game.start() }
    }
}

// MARK: - Panel de cada jugador

private struct PenaltiesPanel: View {
    let game: PenaltiesGame
    let player: Int

    private var me: Player { game.session.players[player] }
    private var isKicker: Bool { game.kicker == player }

    var body: some View {
        VStack(spacing: 10) {
            header
            Group {
                if game.phase == .choosing && !game.hasChosen(player) && me.isHuman {
                    VStack(spacing: 6) {
                        Text(isKicker ? "Patea: ¿a dónde tiras?" : "Atajas: ¿a dónde te lanzas?")
                            .font(Arcade.font(13))
                            .foregroundStyle(.white)
                        PenaltiesGoalPicker(color: me.color, mirrored: !isKicker) { zone in
                            game.choose(zone, by: player)
                        }
                    }
                    .transition(.identity)
                } else {
                    ArcadeLabel(statusText, systemImage: statusSymbol)
                        .font(Arcade.font(13))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(12)
        .frame(maxWidth: 520, maxHeight: .infinity)
        .arcadeFrame(game.phase == .choosing && !game.hasChosen(player) ? me.color : Arcade.darkGray, lineWidth: 4)
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                identity
                Spacer(minLength: 4)
                tally
            }
            .frame(idealWidth: 260, maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { identity }
                HStack(spacing: 8) { tally }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var identity: some View {
        PlayerAvatar(player: me, size: 34)
        VStack(alignment: .leading, spacing: 1) {
            Text(me.name)
                .font(Arcade.font(17))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(isKicker ? "Patea" : "Portero")
                .font(Arcade.font(13))
                .foregroundStyle(me.color)
        }
    }

    @ViewBuilder private var tally: some View {
        PenaltiesKickDots(kicks: game.shootout.kicks[player], color: me.color)
        Text("\(game.shootout.goals[player])")
            .font(Theme.titleFont(26))
            .foregroundStyle(.white)
            .fixedSize()
    }

    private var statusText: String {
        switch game.phase {
        case .choosing:
            if me.isBot && !game.hasChosen(player) { return "Pensando…" }
            return "¡Listo! Esperando al rival"
        case .kicking: return isKicker ? "¡Tiro!" : "¡Atento!"
        case .result(let r):
            switch r {
            case .goal: return isKicker ? "¡Golazo!" : "Te metieron gol"
            case .saved: return isKicker ? "Te lo atajaron" : "¡Atajadón!"
            case .missed: return isKicker ? "Se fue afuera" : "¡Se fue afuera!"
            }
        case .over: return "Fin de la tanda"
        }
    }

    private var statusSymbol: String {
        switch game.phase {
        case .choosing: me.isBot && !game.hasChosen(player) ? "cpu" : "checkmark.circle.fill"
        case .result(.goal): isKicker ? "star.fill" : "xmark.circle"
        case .result: isKicker ? "xmark.circle" : "hand.raised.fill"
        default: "soccerball"
        }
    }
}

/// Puntos de la tanda: verde = gol, rojo = fallado, gris = por patear.
private struct PenaltiesKickDots: View {
    let kicks: [Bool]
    let color: Color

    var body: some View {
        let slots = max(PenaltyShootout.regulationKicks, kicks.count)
        HStack(spacing: 4) {
            ForEach(0..<slots, id: \.self) { k in
                Group {
                    if k < kicks.count {
                        ArcadeSymbol(systemName: kicks[k] ? "checkmark" : "xmark")
                            .foregroundStyle(kicks[k] ? Arcade.green : Arcade.red)
                    } else {
                        Rectangle().strokeBorder(Arcade.gray, lineWidth: 2).frame(width: 11, height: 11)
                    }
                }
                .font(.system(size: 13, weight: .bold))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

/// Arco con 6 zonas para tocar. El portero lo ve "desde adentro" (espejado).
private struct PenaltiesGoalPicker: View {
    let color: Color
    let mirrored: Bool
    var onPick: (PenaltyZone) -> Void

    var body: some View {
        GeometryReader { proxy in
            // En paneles altos y angostos el arco se estira para que cada zona se pueda tocar bien.
            let w = min(proxy.size.width, proxy.size.height * 2.4)
            let h = min(proxy.size.height, max(w / 2.4, min(w, 150)))
            let cellW = w / 3, cellH = h / 2
            ZStack(alignment: .topLeading) {
                // Red
                Canvas { ctx, size in
                    var net = Path()
                    let step: CGFloat = 12
                    var x: CGFloat = 0
                    while x <= size.width { net.move(to: CGPoint(x: x, y: 0)); net.addLine(to: CGPoint(x: x, y: size.height)); x += step }
                    var y: CGFloat = 0
                    while y <= size.height { net.move(to: CGPoint(x: 0, y: y)); net.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                    ctx.stroke(net, with: .color(Arcade.darkGray), lineWidth: 2)
                }
                ForEach(0..<6, id: \.self) { cell in
                    let col = cell % 3, row = cell / 3
                    Button {
                        let zoneCol = mirrored ? 2 - col : col
                        onPick(PenaltyZone(column: zoneCol, row: row))
                    } label: {
                        Rectangle()
                            .fill(color.opacity(0.25))
                            .overlay(Rectangle().strokeBorder(color, lineWidth: 3))
                            .overlay(ArcadeSymbol(systemName: "scope").font(.system(size: min(cellW, cellH) * 0.32, weight: .bold)).foregroundStyle(.white.opacity(0.7)))
                            .padding(4)
                    }
                    .buttonStyle(CardPressStyle())
                    .frame(width: cellW, height: cellH)
                    .offset(x: CGFloat(col) * cellW, y: CGFloat(row) * cellH)
                    .accessibilityLabel(zoneName(col: mirrored ? 2 - col : col, row: row))
                }
            }
            .frame(width: w, height: h)
            .overlay(
                // Postes y travesaño
                PenaltiesGoalFrame()
                    .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .square, lineJoin: .miter))
                    .allowsHitTesting(false)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func zoneName(col: Int, row: Int) -> String {
        let side = ["izquierda", "centro", "derecha"][col]
        return (row == 0 ? "Arriba " : "Abajo ") + side
    }
}

/// Postes y travesaño: forma de "∏".
private struct PenaltiesGoalFrame: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return p
    }
}

// MARK: - Escena central

/// Arco visto desde el pateador, con portero, balón y el resultado.
private struct PenaltiesScene: View {
    let game: PenaltiesGame

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            // En vertical (cara a cara) la escena mira hacia el pateador.
            let wide = size.width >= size.height
            let facingTop = wide && game.kicker == 1
            ZStack {
                Canvas { ctx, s in draw(ctx, size: s) }
                    .pixelated(3)
                if case .result(let r) = game.phase, r != .missed, let shot = game.shot {
                    let goal = goalRect(size)
                    EstallidoView(
                        color: r == .goal ? game.session.players[game.kicker].color : game.session.players[game.keeper].color,
                        cantidad: r == .goal ? 46 : 20, alcance: r == .goal ? 120 : 70
                    )
                    .frame(width: 300, height: 300)
                    .position(
                        x: goal.minX + goal.width * (CGFloat(shot.column) + 0.5) / 3,
                        y: goal.minY + goal.height * (shot.row == 0 ? 0.25 : 0.72)
                    )
                    .allowsHitTesting(false)
                }
                // Contra un bot no hay nadie arriba: el letrero siempre mira a la persona.
                resultBanner
                    .rotationEffect(.degrees(facingTop && game.session.players[1].isBot ? 180 : 0))
            }
            .rotationEffect(.degrees(facingTop ? 180 : 0))
        }
        .padding(6)
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var resultBanner: some View {
        if case .result(let r) = game.phase {
            Text(r == .goal ? "¡GOOOL!" : (r == .saved ? "¡ATAJADA!" : "¡AFUERA!"))
                .font(Theme.titleFont(33))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(8)
                .background(.black)
                .foregroundStyle(r == .goal ? Theme.accent : .white)
                .transition(.identity)
        }
    }

    private var accessibilityText: String {
        let g = game.shootout.goals
        return "Penales. \(game.session.players[0].name) \(g[0]), \(game.session.players[1].name) \(g[1])"
    }

    /// Escena angosta (Duo cerrado): arco casi de lado a lado y más alto.
    private func goalRect(_ size: CGSize) -> CGRect {
        let narrow = size.width < size.height
        let goalW = min(size.width * (narrow ? 0.92 : 0.78), size.height * 1.5)
        let goalH = goalW / (narrow ? 1.7 : 2.6)
        return CGRect(x: (size.width - goalW) / 2, y: size.height * (narrow ? 0.2 : 0.12), width: goalW, height: goalH)
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize) {
        let full = CGRect(origin: .zero, size: size)
        let goal = goalRect(size)
        let goalW = goal.width, goalH = goal.height
        ctx.fill(Path(full), with: .color(Arcade.darkGreen))
        // Cielo negro detrás del arco
        ctx.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: goal.maxY)), with: .color(.black))
        // Franjas de pasto
        let band = max(12, size.height * 0.07)
        var grassY = goal.maxY + band
        while grassY < size.height {
            ctx.fill(Path(CGRect(x: 0, y: grassY, width: size.width, height: band)), with: .color(Arcade.green))
            grassY += band * 2
        }

        // Arco
        var net = Path()
        let step = max(15, goalW / 16)
        var x = goal.minX
        while x <= goal.maxX { net.move(to: CGPoint(x: x, y: goal.minY)); net.addLine(to: CGPoint(x: x, y: goal.maxY)); x += step }
        var y = goal.minY
        while y <= goal.maxY { net.move(to: CGPoint(x: goal.minX, y: y)); net.addLine(to: CGPoint(x: goal.maxX, y: y)); y += step }
        ctx.stroke(net, with: .color(Arcade.gray), lineWidth: 3)
        // Línea de gol y área chica
        var line = Path()
        line.move(to: CGPoint(x: 0, y: goal.maxY)); line.addLine(to: CGPoint(x: size.width, y: goal.maxY))
        ctx.stroke(line, with: .color(.white), lineWidth: 3)
        var frame = Path()
        frame.move(to: CGPoint(x: goal.minX, y: goal.maxY))
        frame.addLine(to: CGPoint(x: goal.minX, y: goal.minY))
        frame.addLine(to: CGPoint(x: goal.maxX, y: goal.minY))
        frame.addLine(to: CGPoint(x: goal.maxX, y: goal.maxY))
        ctx.stroke(frame, with: .color(.white), style: StrokeStyle(lineWidth: max(4, goalW * 0.018), lineCap: .square, lineJoin: .miter))

        let t = game.kickProgress
        let keeperColor = game.session.players[game.keeper].color

        // Portero: del centro hacia su zona.
        let rest = CGPoint(x: goal.midX, y: goal.maxY - goalH * 0.38)
        var keeperTarget = rest
        var tilt: Double = 0
        if let dive = game.dive, game.phase != .choosing {
            keeperTarget = CGPoint(
                x: goal.minX + goalW * (CGFloat(dive.column) + 0.5) / 3,
                y: goal.minY + goalH * (dive.row == 0 ? 0.32 : 0.62)
            )
            tilt = dive.column == 0 ? -70 : (dive.column == 2 ? 70 : 0)
        }
        let kp = CGPoint(x: rest.x + (keeperTarget.x - rest.x) * t, y: rest.y + (keeperTarget.y - rest.y) * t)
        drawKeeper(ctx, at: kp, height: goalH * 0.72, tilt: tilt * Double(t), color: keeperColor)

        // Balón: del punto penal a su zona (o por encima del travesaño si se fue afuera).
        let spot = CGPoint(x: size.width / 2, y: size.height * 0.86)
        var target = spot
        if let shot = game.shot, game.phase != .choosing {
            target = CGPoint(
                x: goal.minX + goalW * (CGFloat(shot.column) + 0.5) / 3,
                y: goal.minY + goalH * (shot.row == 0 ? 0.25 : 0.72)
            )
            if case .result(.missed) = game.phase {
                target = CGPoint(x: target.x + (shot.column == 1 ? 0 : (shot.column == 0 ? -goalW * 0.2 : goalW * 0.2)), y: goal.minY - goalH * 0.35)
            }
            if case .result(.saved) = game.phase {
                target = CGPoint(x: (target.x + kp.x) / 2, y: goal.maxY + goalH * 0.25)
            }
        }
        let bp = CGPoint(x: spot.x + (target.x - spot.x) * t, y: spot.y + (target.y - spot.y) * t)
        let r = max(9, goalH * (0.15 - 0.05 * t))
        ctx.fill(Path(ellipseIn: CGRect(x: bp.x - r, y: bp.y + r * 0.6, width: r * 2, height: r * 0.7)), with: .color(.black))
        var ball = ctx
        ball.translateBy(x: bp.x, y: bp.y)
        ball.rotate(by: .degrees(Double(t) * 540))
        let ballRect = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)
        ball.fill(Path(ellipseIn: ballRect), with: .color(.white))
        // Balón de píxeles: blanco con una mancha al centro y cuatro en la orilla.
        func patch(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
            ball.fill(Path(CGRect(x: x * r - s * r / 2, y: y * r - s * r / 2, width: s * r, height: s * r)), with: .color(.black))
        }
        patch(0, 0, 0.55)
        for (x, y) in [(-0.68, 0), (0.68, 0), (0, -0.68), (0, 0.68)] as [(CGFloat, CGFloat)] { patch(x, y, 0.3) }
    }

    private func drawKeeper(_ ctx: GraphicsContext, at p: CGPoint, height h: CGFloat, tilt: Double, color: Color) {
        var c = ctx
        c.translateBy(x: p.x, y: p.y)
        c.rotate(by: .degrees(tilt))
        let body = CGRect(x: -h * 0.17, y: -h * 0.2, width: h * 0.34, height: h * 0.5)
        // Brazos
        var arms = Path()
        arms.move(to: CGPoint(x: -h * 0.42, y: -h * 0.42))
        arms.addLine(to: CGPoint(x: -h * 0.15, y: -h * 0.12))
        arms.addLine(to: CGPoint(x: h * 0.15, y: -h * 0.12))
        arms.addLine(to: CGPoint(x: h * 0.42, y: -h * 0.42))
        c.stroke(arms, with: .color(color), style: StrokeStyle(lineWidth: h * 0.1, lineCap: .square, lineJoin: .miter))
        // Piernas
        var legs = Path()
        legs.move(to: CGPoint(x: -h * 0.09, y: h * 0.28)); legs.addLine(to: CGPoint(x: -h * 0.16, y: h * 0.55))
        legs.move(to: CGPoint(x: h * 0.09, y: h * 0.28)); legs.addLine(to: CGPoint(x: h * 0.16, y: h * 0.55))
        c.stroke(legs, with: .color(.white), style: StrokeStyle(lineWidth: h * 0.09, lineCap: .square))
        c.fill(Path(body), with: .color(color))
        // Guantes
        for gx in [-h * 0.42, h * 0.42] {
            c.fill(Path(ellipseIn: CGRect(x: gx - h * 0.07, y: -h * 0.49, width: h * 0.14, height: h * 0.14)), with: .color(.white))
        }
        // Cabeza
        c.fill(Path(ellipseIn: CGRect(x: -h * 0.11, y: -h * 0.44, width: h * 0.22, height: h * 0.22)), with: .color(Color(hex: 0xF1C27D)))
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.medium))]
    return GameHostView(session: GameSession(definition: PenaltiesModule.definition, players: players, store: nil))
}
