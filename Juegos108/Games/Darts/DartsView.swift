import SwiftUI

/// Un dardo clavado en la diana.
struct PlacedDart: Identifiable, Equatable {
    let id = UUID()
    let position: CGPoint // normalizado
    let player: Int
    let hit: DartsBoard.Hit
}

/// Puntería con dos barras: primero la altura, luego el lado. Cada una va y viene sin parar.
enum DartsPunteria: Equatable {
    case altura(desde: Date)
    case lado(altura: CGFloat, desde: Date)

    /// Hasta dónde llega la barra (un poco más allá del borde: también se puede fallar).
    static let tope: CGFloat = 1.1
    /// Velocidad en radios de la diana por segundo.
    static let velocidad: CGFloat = 1.6

    /// Posición de la barra tras `t` segundos: de -tope a tope y de regreso, a velocidad constante.
    static func posicion(tras t: TimeInterval) -> CGFloat {
        let largo = tope * 2
        let d = (CGFloat(max(0, t)) * velocidad).truncatingRemainder(dividingBy: largo * 2)
        return d <= largo ? d - tope : largo * 2 - d - tope
    }

    var desde: Date {
        switch self {
        case .altura(let desde), .lado(_, let desde): desde
        }
    }
}

/// Estado de una ronda de Dardos 301.
@MainActor
@Observable
final class DartsGame {
    nonisolated static let startScore = 301
    nonisolated static let maxRounds = 10
    static let dartsPerTurn = 3
    /// Dispersión del tiro humano (en radios normalizados): la dificultad está en las barras.
    static let humanSpread: CGFloat = 0.012

    let session: GameSession
    private(set) var remaining: [Int]
    private(set) var current: Int
    private(set) var round = 1
    private(set) var turnDarts: [PlacedDart] = []
    private(set) var message = ""
    private(set) var busy = false
    private(set) var isOver = false
    /// Mira del bot (para animarla).
    private(set) var botAim: CGPoint?
    /// Barras del humano; `nil` si no le toca lanzar.
    private(set) var punteria: DartsPunteria?
    private var turnStart: Int
    private let firstPlayer: Int

    init(session: GameSession) {
        self.session = session
        self.remaining = Array(repeating: Self.startScore, count: session.players.count)
        self.current = session.startingPlayerIndex
        self.firstPlayer = session.startingPlayerIndex
        self.turnStart = Self.startScore
    }

    var currentPlayer: Player { session.players[current] }
    var canHumanThrow: Bool { !busy && !isOver && currentPlayer.isHuman }
    var dartNumber: Int { turnDarts.count + 1 }

    func start() {
        message = "Turno de \(currentPlayer.name)"
        nextThrow()
    }

    /// Arranca las barras si lanza una persona (tras `pausa` segundos), o la jugada del bot.
    private func nextThrow(pausa: TimeInterval = 0) {
        punteria = canHumanThrow ? .altura(desde: .now.addingTimeInterval(pausa)) : nil
        runBotIfNeeded()
    }

    /// Dónde va la barra que se mueve. El reloj se detiene con la partida en pausa.
    func barra(at date: Date) -> CGFloat {
        guard let punteria else { return 0 }
        return DartsPunteria.posicion(tras: session.activeTime(from: punteria.desde, to: date))
    }

    /// Un toque: fija la altura o, si ya está fija, fija el lado y lanza.
    func tap(at date: Date = .now) {
        guard canHumanThrow, session.isRunning, let punteria else { return }
        // Un toque doble sin querer no debe lanzar el dardo.
        guard session.activeTime(from: punteria.desde, to: date) > 0.12 else { return }
        let valor = barra(at: date)
        switch punteria {
        case .altura:
            Haptics.selection()
            Sonido.play(.seleccion)
            self.punteria = .lado(altura: valor, desde: date)
        case .lado(let altura, _):
            self.punteria = nil
            land(DartsAI.scatter(CGPoint(x: valor, y: altura), sigma: Self.humanSpread))
        }
    }

    private func land(_ point: CGPoint) {
        let hit = DartsBoard.score(at: point)
        turnDarts.append(PlacedDart(position: point, player: current, hit: hit))
        if hit.points == 0 {
            Haptics.tap()
            Sonido.play(.dardo, notas: -7)
        } else if hit.multiplier >= 2 {
            Haptics.thud()
            Sonido.play(.diana, notas: hit.multiplier == 3 ? 5 : 0)
            Impacto.golpe(hit.multiplier == 3 ? .medio : .leve)
        } else {
            Haptics.hit()
            Sonido.play(.dardo)
        }

        let after = remaining[current] - hit.points
        if after < 0 {
            remaining[current] = turnStart
            message = "¡Te pasaste! \(hit.label) no cuenta"
            Haptics.error()
            Sonido.play(.error)
            Impacto.golpe(.medio, color: Arcade.red)
            endTurn()
        } else if after == 0 {
            remaining[current] = 0
            message = "¡\(hit.label) y cierra en cero!"
            isOver = true
            let winner = current
            let scores = remaining
            Task {
                guard await session.wait(.milliseconds(1200)) else { return }
                session.finish(winner: winner, scores: scores)
            }
        } else {
            remaining[current] = after
            message = turnDarts.map(\.hit.label).joined(separator: " · ")
            if turnDarts.count >= Self.dartsPerTurn {
                endTurn()
            } else {
                nextThrow(pausa: 0.5) // deja ver dónde cayó el dardo
            }
        }
    }

    private func endTurn() {
        busy = true
        Task {
            guard await session.wait(.milliseconds(1400)) else { return }
            guard !isOver else { return }
            turnDarts.removeAll()
            let next = (current + 1) % session.players.count
            if next == firstPlayer {
                if round >= Self.maxRounds {
                    finishByRounds()
                    return
                }
                round += 1
            }
            current = next
            turnStart = remaining[current]
            message = "Turno de \(currentPlayer.name)"
            busy = false
            nextThrow()
        }
    }

    private func finishByRounds() {
        isOver = true
        let scores = remaining
        message = "Se acabaron las rondas"
        Task {
            guard await session.wait(.milliseconds(900)) else { return }
            if scores[0] == scores[1] {
                session.finishDraw(scores: scores)
            } else {
                session.finish(winner: scores[0] < scores[1] ? 0 : 1, scores: scores)
            }
        }
    }

    private func runBotIfNeeded() {
        guard !isOver, let difficulty = currentPlayer.botDifficulty else { return }
        busy = true
        let me = current
        let dartIndex = turnDarts.count
        Task {
            guard await session.wait(.milliseconds(650)) else { return }
            guard !isOver, current == me, turnDarts.count == dartIndex else { return }
            let target = DartsAI.target(remaining: remaining[me], difficulty: difficulty)
            withAnimation(.easeInOut(duration: 0.55)) { botAim = target }
            guard await session.wait(.milliseconds(700)) else { return }
            guard !isOver, current == me else { return }
            botAim = nil
            busy = false
            // `land` vuelve a llamar a nextThrow para el siguiente dardo.
            withAnimation(.linear(duration: 0.14)) {
                land(DartsAI.scatter(target, sigma: DartsAI.spread(difficulty)))
            }
        }
    }
}

struct DartsView: View {
    let session: GameSession
    @State private var game: DartsGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: DartsGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            DartboardView(game: game)
                .padding(12)
        } secondary: {
            DuelHUD(
                session: session,
                activeIndex: game.isOver ? nil : game.current,
                detail: { "\(game.remaining[$0])" },
                caption: { i in
                    i == game.current && !game.isOver
                        ? "Ronda \(game.round)/\(DartsGame.maxRounds) · dardo \(min(game.dartNumber, DartsGame.dartsPerTurn))/\(DartsGame.dartsPerTurn)"
                        : "Ronda \(game.round)/\(DartsGame.maxRounds)"
                },
                message: message
            )
            .dejaEspacioSalir()
        }
        .giraHacia(game.current, en: session)
        .onAppear { game.start() }
    }

    private var message: String {
        switch game.punteria {
        case .altura: "¡Toca para la altura!"
        case .lado: "¡Toca para lanzar!"
        case nil: game.message
        }
    }
}

/// Diana dibujada + barras para apuntar + dardos.
struct DartboardView: View {
    let game: DartsGame
    /// El toque cuenta al bajar el dedo, no al levantarlo: aquí importa el momento justo.
    @State private var didTap = false
    @GestureState private var isPressed = false

    private static let barWidth: CGFloat = 20

    var body: some View {
        GeometryReader { proxy in
            let room = Self.barWidth + 6
            let side = max(0, min(proxy.size.width, proxy.size.height) - room)
            let radius = side / 2 / 1.3
            // Diana y barras centradas como un solo bloque: una barra a la izquierda, otra abajo.
            let center = CGPoint(x: (proxy.size.width + room) / 2, y: (proxy.size.height - room) / 2)

            ZStack {
                Canvas { ctx, _ in
                    DartboardRenderer.draw(ctx, center: center, radius: radius)
                }
                .pixelated(3)
                .allowsHitTesting(false)
                Canvas { ctx, _ in
                    DartboardRenderer.drawNumbers(ctx, center: center, radius: radius)
                }

                ForEach(game.turnDarts) { dart in
                    if dart.hit.points > 0 {
                        // Doble y triple revientan más grande.
                        let boom = CGFloat(dart.hit.multiplier)
                        EstallidoView(color: game.session.players[dart.player].color, cantidad: 8 + Int(boom) * 9, alcance: 30 + boom * 26)
                            .frame(width: 260, height: 260)
                            .position(screen(dart.position, center, radius))
                            .allowsHitTesting(false)
                    }
                    DartMarker(color: game.session.players[dart.player].color, label: dart.hit.label)
                        .position(screen(dart.position, center, radius))
                        .transition(.identity)
                }

                if let botAim = game.botAim {
                    Reticle(color: game.currentPlayer.color)
                        .position(screen(botAim, center, radius))
                }

                TimelineView(.animation(paused: game.punteria == nil || !game.session.isRunning)) { timeline in
                    Canvas { ctx, _ in
                        drawBars(ctx, center: center, radius: radius, moving: game.barra(at: timeline.date))
                    }
                }
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isPressed) { _, pressed, _ in pressed = true }
                    .onChanged { _ in
                        guard !didTap else { return }
                        didTap = true
                        throwOrAim()
                    }
                    .onEnded { _ in didTap = false }
            )
            // Si el sistema cancela el toque, `onEnded` no llega: esto deja lista la diana igual.
            .onChange(of: isPressed) { _, pressed in
                if !pressed { didTap = false }
            }
            .animation(.linear(duration: 0.14), value: game.turnDarts)
        }
        .accessibilityElement()
        .accessibilityLabel("Diana. El primer toque fija la altura y el segundo lanza el dardo.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { throwOrAim() }
    }

    private func throwOrAim() {
        withAnimation(.linear(duration: 0.14)) { game.tap() }
    }

    /// Las dos barras con su marca y, sobre la diana, la línea que le corresponde a cada una.
    private func drawBars(_ ctx: GraphicsContext, center c: CGPoint, radius r: CGFloat, moving: CGFloat) {
        let color = game.currentPlayer.color
        let reach = DartsPunteria.tope * r
        let edge = r * 1.3 + 6
        let w = Self.barWidth
        let vertical = CGRect(x: c.x - edge - w, y: c.y - reach - 6, width: w, height: reach * 2 + 12)
        let horizontal = CGRect(x: c.x - reach - 6, y: c.y + edge, width: reach * 2 + 12, height: w)
        var height: CGFloat?, across: CGFloat?
        var isAimingAcross = false
        switch game.punteria {
        case .altura: height = moving
        case .lado(let fixed, _): height = fixed; across = moving; isAimingAcross = true
        case nil: break
        }

        for (bar, isLive) in [(vertical, height != nil && !isAimingAcross), (horizontal, isAimingAcross)] {
            ctx.fill(Path(bar), with: .color(.black))
            // Al centro de cada barra está el centro de la diana.
            ctx.fill(Path(CGRect(x: bar.midX - 3, y: bar.midY - 3, width: 6, height: 6)), with: .color(Arcade.green))
            ctx.stroke(Path(bar.insetBy(dx: 1.5, dy: 1.5)), with: .color(isLive ? color : Arcade.darkGray), lineWidth: 3)
        }
        if let height {
            let y = c.y + height * r
            let tint = isAimingAcross ? color : Arcade.yellow
            line(ctx, CGRect(x: c.x - r * 1.27, y: y - 2, width: r * 2.54, height: 4), tint)
            line(ctx, CGRect(x: vertical.minX, y: y - 4, width: w, height: 8), tint)
        }
        if let height, let across {
            let x = c.x + across * r
            line(ctx, CGRect(x: x - 2, y: c.y - r * 1.27, width: 4, height: r * 2.54), Arcade.yellow)
            line(ctx, CGRect(x: x - 4, y: horizontal.minY, width: 8, height: w), Arcade.yellow)
            line(ctx, CGRect(x: x - 6, y: c.y + height * r - 6, width: 12, height: 12), .white)
        }
    }

    /// Bloque de color con orilla negra, para que se lea sobre cualquier parte de la diana.
    private func line(_ ctx: GraphicsContext, _ rect: CGRect, _ color: Color) {
        ctx.fill(Path(rect.insetBy(dx: -2, dy: -2)), with: .color(.black))
        ctx.fill(Path(rect), with: .color(color))
    }

    private func screen(_ p: CGPoint, _ c: CGPoint, _ r: CGFloat) -> CGPoint {
        CGPoint(x: c.x + p.x * r, y: c.y + p.y * r)
    }
}

struct Reticle: View {
    let color: Color

    var body: some View {
        ZStack {
            Rectangle().strokeBorder(.black, lineWidth: 8)
            Rectangle().strokeBorder(color, lineWidth: 4).padding(2)
            Rectangle().fill(.black).frame(width: 8, height: 8)
            Rectangle().fill(Arcade.cyan).frame(width: 4, height: 4)
        }
        .frame(width: 40, height: 40)
        .allowsHitTesting(false)
    }
}

struct DartMarker: View {
    let color: Color
    let label: String

    var body: some View {
        ZStack {
            Rectangle()
                .fill(color)
                .frame(width: 15, height: 15)
                .overlay(Rectangle().strokeBorder(.black, lineWidth: 3))
            Text(label)
                .font(Arcade.font(13))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.black, in: Rectangle())
                .offset(y: -19)
        }
        .allowsHitTesting(false)
    }
}

/// Dibuja la diana clásica (negro/crema, rojo/verde).
enum DartboardRenderer {
    static let black = Color.black
    static let cream = Color.white
    static let red = Arcade.red
    static let green = Arcade.green

    static func draw(_ ctx: GraphicsContext, center c: CGPoint, radius R: CGFloat) {
        func pt(_ deg: Double, _ r: CGFloat) -> CGPoint {
            let p = DartsBoard.polar(deg, r * R)
            return CGPoint(x: c.x + p.x, y: c.y + p.y)
        }
        func circle(_ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: c.x - r * R, y: c.y - r * R, width: 2 * r * R, height: 2 * r * R))
        }
        func sector(_ index: Int, _ r0: CGFloat, _ r1: CGFloat) -> Path {
            let a0 = Double(index) * 18 - 9
            var p = Path()
            let steps = 8
            for s in 0...steps {
                let a = a0 + 18 * Double(s) / Double(steps)
                if s == 0 { p.move(to: pt(a, r1)) } else { p.addLine(to: pt(a, r1)) }
            }
            for s in stride(from: steps, through: 0, by: -1) {
                p.addLine(to: pt(a0 + 18 * Double(s) / Double(steps), r0))
            }
            p.closeSubpath()
            return p
        }

        ctx.fill(circle(1.28), with: .color(.black))
        ctx.stroke(circle(1.27), with: .color(Arcade.blue), lineWidth: 6)

        for i in 0..<20 {
            let even = i % 2 == 0
            let single = even ? black : cream
            let multi = even ? red : green
            ctx.fill(sector(i, DartsBoard.doubleInner, 1), with: .color(multi))
            ctx.fill(sector(i, DartsBoard.tripleOuter, DartsBoard.doubleInner), with: .color(single))
            ctx.fill(sector(i, DartsBoard.tripleInner, DartsBoard.tripleOuter), with: .color(multi))
            ctx.fill(sector(i, DartsBoard.outerBullRadius, DartsBoard.tripleInner), with: .color(single))
        }
        ctx.fill(circle(DartsBoard.outerBullRadius), with: .color(green))
        ctx.fill(circle(DartsBoard.bullRadius), with: .color(red))

        // Alambres
        let wire = GraphicsContext.Shading.color(Arcade.darkGray)
        let wireWidth: CGFloat = 3
        for r in [1, DartsBoard.doubleInner, DartsBoard.tripleOuter, DartsBoard.tripleInner, DartsBoard.outerBullRadius, DartsBoard.bullRadius] {
            ctx.stroke(circle(r), with: wire, lineWidth: wireWidth)
        }
        var spokes = Path()
        for i in 0..<20 {
            let a = Double(i) * 18 - 9
            spokes.move(to: pt(a, DartsBoard.outerBullRadius))
            spokes.addLine(to: pt(a, 1))
        }
        ctx.stroke(spokes, with: wire, lineWidth: wireWidth)

    }

    /// Números alrededor de la diana (van nítidos).
    static func drawNumbers(_ ctx: GraphicsContext, center c: CGPoint, radius R: CGFloat) {
        func pt(_ deg: Double, _ r: CGFloat) -> CGPoint {
            let p = DartsBoard.polar(deg, r * R)
            return CGPoint(x: c.x + p.x, y: c.y + p.y)
        }
        for (i, n) in DartsBoard.numbers.enumerated() {
            ctx.draw(
                Text("\(n)")
                    .font(Arcade.font(R * 0.13))
                    .foregroundStyle(.white),
                at: pt(Double(i) * 18, 1.14)
            )
        }
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: DartsModule.definition, players: players, store: nil))
}
