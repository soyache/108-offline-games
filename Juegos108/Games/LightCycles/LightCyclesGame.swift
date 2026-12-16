import SwiftUI

/// Tiempo real, controles y dibujo de las motos de luz (al estilo de `PongEngine`).
@MainActor
final class LightCyclesGame {
    nonisolated static let roundsToWin = 3
    /// Celdas a lo ancho de la pantalla.
    nonisolated static let cellsAcross = 24

    let players: [Player]
    private(set) var points = [0, 0]
    private(set) var isOver = false
    var onGameOver: ((Int, [Int]) -> Void)?

    private(set) var board: LightCyclesBoard?
    private var roundNumber = 0
    private var roundStart: Date?
    private var lastTick: Date?
    private var lastFrame: Date?
    private var tickInterval: Double = 0.105
    private var roundEndedAt: Date?
    private var lastRoundWinner: Int??
    private var pendingTurns: [[LightCyclesDir]] = [[], []]
    private var anchors: [ObjectIdentifier: CGPoint] = [:]
    private var rng = SystemRandomNumberGenerator()
    /// Chispas de golpes y puntos, en coordenadas de pantalla.
    private let fx = Chispas()
    /// Choques que falta dibujar: la posición en pantalla se sabe al dibujar.
    private var newCrashes: [Int] = []
    private var lastCount = 0

    // Geometría de pantalla
    private var size: CGSize = .zero
    private var horizontal: Bool { size.width > size.height }
    private var L: CGFloat { max(size.width, size.height) }
    private var W: CGFloat { min(size.width, size.height) }

    init(players: [Player]) {
        self.players = players
    }

    static let countdown: Double = 2.4

    // MARK: Ciclo

    func step(now: Date, size newSize: CGSize) {
        size = newSize
        fx.avanza(hasta: now)
        guard W > 0, !isOver else { return }
        // Tras una pausa los relojes se corren: las motos siguen donde estaban, sin recuperar el tiempo.
        if let lastFrame, now.timeIntervalSince(lastFrame) > 0.25 {
            let gap = now.timeIntervalSince(lastFrame)
            roundStart = roundStart?.addingTimeInterval(gap)
            lastTick = lastTick?.addingTimeInterval(gap)
            roundEndedAt = roundEndedAt?.addingTimeInterval(gap)
        }
        lastFrame = now
        if board == nil { newRound(now: now) }

        if let ended = roundEndedAt {
            if now.timeIntervalSince(ended) > 1.6, !isOver { newRound(now: now) }
            return
        }
        if let start = roundStart { countdownBeep(elapsed: now.timeIntervalSince(start)) }
        guard let start = roundStart, now.timeIntervalSince(start) >= Self.countdown else { return }
        if lastTick == nil { lastTick = now }
        var ticks = 0
        while let last = lastTick, now.timeIntervalSince(last) >= tickInterval, ticks < 3 {
            lastTick = last.addingTimeInterval(tickInterval)
            tick(now: now)
            ticks += 1
            if roundEndedAt != nil { break }
        }
    }

    /// 2, 1 y "¡Ya!".
    private func countdownBeep(elapsed t: Double) {
        let count = t < 0.9 ? 99 : max(0, Int(ceil(Self.countdown - t)))
        guard count != lastCount else { return }
        lastCount = count
        if count == 0 { Sonido.play(.salida) } else if count < 99 { Sonido.play(.cuenta) }
    }

    private func newRound(now: Date) {
        let cell = W / CGFloat(Self.cellsAcross)
        let length = max(20, Int(L / cell))
        board = LightCyclesBoard(length: length, width: Self.cellsAcross)
        roundNumber += 1
        roundStart = now
        lastTick = nil
        roundEndedAt = nil
        tickInterval = 0.105
        pendingTurns = [[], []]
    }

    private func tick(now: Date) {
        guard var b = board else { return }
        for i in 0..<2 {
            if let d = players[i].botDifficulty {
                b.turn(i, to: LightCyclesAI.choose(board: b, me: i, difficulty: d, using: &rng))
            } else if !pendingTurns[i].isEmpty {
                b.turn(i, to: pendingTurns[i].removeFirst())
            }
        }
        b.advance()
        // Se acelera poco a poco.
        tickInterval = max(0.06, tickInterval * 0.997)
        board = b
        if b.isRoundOver {
            roundEndedAt = now
            let w = b.roundWinner
            lastRoundWinner = .some(w)
            Haptics.thud()
            Sonido.play(.choque)
            newCrashes = (0..<2).filter { b.crashed[$0] }
            Impacto.golpe(.fuerte, color: w.map { players[$0].color } ?? Arcade.yellow)
            if let w {
                points[w] += 1
                if points[w] >= Self.roundsToWin {
                    isOver = true
                    onGameOver?(w, points)
                }
            }
        }
    }

    // MARK: Controles: deslizar el dedo en tu mitad

    func touchesChanged(_ touches: [TouchPoint]) {
        let ids = Set(touches.map(\.id))
        anchors = anchors.filter { ids.contains($0.key) }
        for t in touches {
            let anchor = anchors[t.id] ?? t.began
            let dx = t.location.x - anchor.x, dy = t.location.y - anchor.y
            guard hypot(dx, dy) > 22 else {
                if anchors[t.id] == nil { anchors[t.id] = t.began }
                continue
            }
            anchors[t.id] = t.location
            let player = side(of: t.began)
            guard players[player].isHuman, let d = direction(screenDX: dx, screenDY: dy) else { continue }
            enqueue(d, for: player)
        }
    }

    private func enqueue(_ d: LightCyclesDir, for player: Int) {
        guard let b = board else { return }
        let last = pendingTurns[player].last ?? b.dirs[player]
        guard d != last, d != last.opposite, pendingTurns[player].count < 2 else { return }
        pendingTurns[player].append(d)
        Haptics.selection()
        Sonido.play(.giro, notas: player == 0 ? 0 : 5)
    }

    private func side(of p: CGPoint) -> Int {
        toField(p).x < L / 2 ? 0 : 1
    }

    /// Vector de pantalla → dirección en la cuadrícula.
    private func direction(screenDX dx: CGFloat, screenDY dy: CGFloat) -> LightCyclesDir? {
        // Campo: horizontal → (u, v) = (x, y); vertical → u = -y, v = x.
        let du = horizontal ? dx : -dy
        let dv = horizontal ? dy : dx
        if abs(du) > abs(dv) { return du > 0 ? .up : .down }
        return dv > 0 ? .right : .left
    }

    // MARK: Coordenadas

    private func toScreen(_ p: CGPoint) -> CGPoint {
        horizontal ? p : CGPoint(x: p.y, y: L - p.x)
    }

    private func toField(_ p: CGPoint) -> CGPoint {
        horizontal ? p : CGPoint(x: L - p.y, y: p.x)
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext, size: CGSize, now: Date) {
        guard let b = board, W > 0 else { return }
        let full = CGRect(origin: .zero, size: size)
        ctx.fill(Path(full), with: .color(.black))

        let cell = min(L / CGFloat(b.length), W / CGFloat(b.width))
        let offU = (L - cell * CGFloat(b.length)) / 2
        let offV = (W - cell * CGFloat(b.width)) / 2
        func center(_ c: LightCyclesCell) -> CGPoint {
            toScreen(CGPoint(x: offU + (CGFloat(c.u) + 0.5) * cell, y: offV + (CGFloat(c.v) + 0.5) * cell))
        }

        // Un punto en cada cruce, del color del dueño de esa mitad.
        var halves = [Path(), Path()]
        for u in 1..<b.length {
            for v in 1..<b.width {
                let p = toScreen(CGPoint(x: offU + CGFloat(u) * cell, y: offV + CGFloat(v) * cell))
                halves[u * 2 < b.length ? 0 : 1].addRect(CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4))
            }
        }
        for i in 0..<2 { ctx.fill(halves[i], with: .color(players[i].color.opacity(0.55))) }
        let borderA = toScreen(CGPoint(x: offU, y: offV))
        let borderB = toScreen(CGPoint(x: offU + cell * CGFloat(b.length), y: offV + cell * CGFloat(b.width)))
        let border = CGRect(x: min(borderA.x, borderB.x), y: min(borderA.y, borderB.y), width: abs(borderA.x - borderB.x), height: abs(borderA.y - borderB.y))
        ctx.stroke(Path(border.insetBy(dx: 3, dy: 3)), with: .color(.white), lineWidth: 6)

        // Estelas
        for i in 0..<2 {
            let color = players[i].color
            var path = Path()
            path.addLines(b.paths[i].map(center))
            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: cell * 0.62, lineCap: .square, lineJoin: .miter))
            // Cabeza
            let h = center(b.heads[i])
            let r = cell * (b.crashed[i] ? 1.1 : 0.55)
            let crashColor = Int(now.timeIntervalSinceReferenceDate * 10) % 2 == 0 ? Arcade.yellow : Arcade.red
            ctx.fill(Path(CGRect(x: h.x - r, y: h.y - r, width: r * 2, height: r * 2)), with: .color(b.crashed[i] ? crashColor : color))
            // Cabeza del color de su dueño con centro blanco: se sabe de quién es desde la cuenta regresiva.
            let eye = cell * 0.24
            if !b.crashed[i] { ctx.fill(Path(CGRect(x: h.x - eye, y: h.y - eye, width: eye * 2, height: eye * 2)), with: .color(.white)) }
        }
        for i in newCrashes {
            let p = center(b.heads[i])
            fx.estallido(en: p, color: players[i].color, cantidad: 46, velocidad: 320, lado: 7, vida: 0.9)
            fx.estallido(en: p, color: Arcade.yellow, cantidad: 18, velocidad: 200, lado: 6)
            fx.onda(en: p, color: .white, radio: 70)
        }
        newCrashes = []
        fx.dibuja(ctx)
    }

    /// Marcadores y mensajes (van nítidos).
    func drawText(_ ctx: GraphicsContext, size: CGSize, now: Date) {
        guard board != nil, W > 0 else { return }
        // Marcador y mensajes, orientados a cada jugador
        for i in 0..<2 {
            var c = ctx
            let p = toScreen(CGPoint(x: i == 0 ? L * 0.25 : L * 0.75, y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: textRotation(i))
            let name = players[i].name
            c.arcadeText("\(name)  \(points[i]) – \(points[1 - i])", size: 17, color: players[i].color, at: CGPoint(x: 0, y: min(W * 0.36, L * 0.2)))
            if let msg = message(for: i, now: now) {
                c.arcadeText(msg, size: min(50, W * 0.1), at: .zero)
            }
        }
    }

    private func message(for i: Int, now: Date) -> String? {
        if roundEndedAt != nil, let w = lastRoundWinner {
            if isOver { return w == i ? "¡Ganaste!" : "Perdiste" }
            switch w {
            case .some(let winner): return winner == i ? "¡Punto!" : "¡Chocaste!"
            case .none: return "¡Choque doble!"
            }
        }
        if let start = roundStart {
            let t = now.timeIntervalSince(start)
            if t < Self.countdown {
                if t < 0.9 { return "Ronda \(roundNumber)" }
                let n = Int(ceil(Self.countdown - t))
                return n > 0 ? "\(n)" : nil
            }
            if t < Self.countdown + 0.4 { return "¡Ya!" }
        }
        return nil
    }

    private func textRotation(_ i: Int) -> Angle {
        if horizontal { return .degrees(i == 0 ? 90 : -90) }
        return .degrees(i == 0 ? 0 : 180)
    }
}
