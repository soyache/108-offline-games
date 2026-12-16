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

    private var board: LightCyclesBoard?
    private var roundNumber = 0
    private var roundStart: Date?
    private var lastTick: Date?
    private var tickInterval: Double = 0.105
    private var roundEndedAt: Date?
    private var lastRoundWinner: Int??
    private var pendingTurns: [[LightCyclesDir]] = [[], []]
    private var anchors: [ObjectIdentifier: CGPoint] = [:]
    private var rng = SystemRandomNumberGenerator()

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
        guard W > 0, !isOver else { return }
        if board == nil { newRound(now: now) }

        if let ended = roundEndedAt {
            if now.timeIntervalSince(ended) > 1.6, !isOver { newRound(now: now) }
            return
        }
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
            if let w {
                points[w] += 1
                if points[w] >= Self.roundsToWin {
                    isOver = true
                    let final = points
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .milliseconds(1200))
                        self?.onGameOver?(w, final)
                    }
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
        ctx.fill(Path(roundedRect: full, cornerRadius: 22), with: .color(Color(hex: 0x05060F)))

        let cell = min(L / CGFloat(b.length), W / CGFloat(b.width))
        let offU = (L - cell * CGFloat(b.length)) / 2
        let offV = (W - cell * CGFloat(b.width)) / 2
        func center(_ c: LightCyclesCell) -> CGPoint {
            toScreen(CGPoint(x: offU + (CGFloat(c.u) + 0.5) * cell, y: offV + (CGFloat(c.v) + 0.5) * cell))
        }

        // Cuadrícula
        var grid = Path()
        for u in 0...b.length {
            let x = offU + CGFloat(u) * cell
            grid.move(to: toScreen(CGPoint(x: x, y: offV)))
            grid.addLine(to: toScreen(CGPoint(x: x, y: offV + cell * CGFloat(b.width))))
        }
        for v in 0...b.width {
            let y = offV + CGFloat(v) * cell
            grid.move(to: toScreen(CGPoint(x: offU, y: y)))
            grid.addLine(to: toScreen(CGPoint(x: offU + cell * CGFloat(b.length), y: y)))
        }
        ctx.stroke(grid, with: .color(Color(hex: 0x38D6FF).opacity(0.08)), lineWidth: 1)
        // Mitades de cada jugador
        for i in 0..<2 {
            let u0 = i == 0 ? offU : offU + cell * CGFloat(b.length) / 2
            let a = toScreen(CGPoint(x: u0, y: offV))
            let c = toScreen(CGPoint(x: u0 + cell * CGFloat(b.length) / 2, y: offV + cell * CGFloat(b.width)))
            let rect = CGRect(x: min(a.x, c.x), y: min(a.y, c.y), width: abs(a.x - c.x), height: abs(a.y - c.y))
            ctx.fill(Path(rect), with: .color(players[i].color.opacity(0.035)))
        }
        let borderA = toScreen(CGPoint(x: offU, y: offV))
        let borderB = toScreen(CGPoint(x: offU + cell * CGFloat(b.length), y: offV + cell * CGFloat(b.width)))
        let border = CGRect(x: min(borderA.x, borderB.x), y: min(borderA.y, borderB.y), width: abs(borderA.x - borderB.x), height: abs(borderA.y - borderB.y))
        ctx.stroke(Path(roundedRect: border, cornerRadius: 6), with: .color(.white.opacity(0.35)), lineWidth: 2)

        // Estelas
        for i in 0..<2 {
            let color = players[i].color
            var path = Path()
            path.addLines(b.paths[i].map(center))
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: color, radius: cell * 0.6))
                layer.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: cell * 0.42, lineCap: .round, lineJoin: .round))
            }
            ctx.stroke(path, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: cell * 0.12, lineCap: .round, lineJoin: .round))
            // Cabeza
            let h = center(b.heads[i])
            let r = cell * (b.crashed[i] ? 0.9 : 0.42)
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: b.crashed[i] ? .white : color, radius: cell))
                layer.fill(Path(ellipseIn: CGRect(x: h.x - r, y: h.y - r, width: r * 2, height: r * 2)), with: .color(b.crashed[i] ? Color(hex: 0xFFC733) : .white))
            }
        }

        // Marcador y mensajes, orientados a cada jugador
        for i in 0..<2 {
            var c = ctx
            let p = toScreen(CGPoint(x: i == 0 ? L * 0.25 : L * 0.75, y: W / 2))
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: textRotation(i))
            let name = players[i].name
            c.draw(Text("\(name)  \(points[i]) – \(points[1 - i])")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.35)), at: CGPoint(x: 0, y: W * 0.36))
            if let msg = message(for: i, now: now) {
                c.draw(Text(msg)
                    .font(.system(size: min(44, W * 0.1), weight: .heavy, design: .rounded))
                    .foregroundStyle(.white), at: .zero)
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
