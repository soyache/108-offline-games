import SwiftUI

/// Las 7 piezas de cuatro cuadros.
enum BloquesKind: Int, CaseIterable {
    case i, o, t, s, z, j, l

    /// Tamaño de la caja donde gira la pieza.
    var box: Int {
        switch self {
        case .i: 4
        case .o: 2
        default: 3
        }
    }

    /// Celdas en la orientación inicial (x a la derecha, y hacia abajo).
    var baseCells: [BloquesCell] {
        switch self {
        case .i: [.init(0, 1), .init(1, 1), .init(2, 1), .init(3, 1)]
        case .o: [.init(0, 0), .init(1, 0), .init(0, 1), .init(1, 1)]
        case .t: [.init(1, 0), .init(0, 1), .init(1, 1), .init(2, 1)]
        case .s: [.init(1, 0), .init(2, 0), .init(0, 1), .init(1, 1)]
        case .z: [.init(0, 0), .init(1, 0), .init(1, 1), .init(2, 1)]
        case .j: [.init(0, 0), .init(0, 1), .init(1, 1), .init(2, 1)]
        case .l: [.init(2, 0), .init(0, 1), .init(1, 1), .init(2, 1)]
        }
    }

    /// Celdas tras `rotation` giros en sentido horario.
    func cells(rotation: Int) -> [BloquesCell] {
        let turns = ((rotation % 4) + 4) % 4
        var cells = baseCells
        for _ in 0..<turns {
            cells = cells.map { BloquesCell(box - 1 - $0.y, $0.x) }
        }
        return cells
    }

    var color: Color {
        switch self {
        case .i: Color(hex: 0x38D6FF)
        case .o: Color(hex: 0xFFD23F)
        case .t: Color(hex: 0xB65CFF)
        case .s: Color(hex: 0x3DDC84)
        case .z: Color(hex: 0xFF4D5E)
        case .j: Color(hex: 0x4D8BFF)
        case .l: Color(hex: 0xFF8A3D)
        }
    }
}

struct BloquesCell: Hashable {
    var x: Int
    var y: Int
    init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }
}

struct BloquesPiece: Equatable {
    var kind: BloquesKind
    var rotation = 0
    var x: Int
    var y: Int

    var cells: [BloquesCell] {
        kind.cells(rotation: rotation).map { BloquesCell($0.x + x, $0.y + y) }
    }

    func moved(_ dx: Int, _ dy: Int) -> BloquesPiece {
        var p = self
        p.x += dx
        p.y += dy
        return p
    }
}

/// Motor de Bloques: tablero de 10 × 20 (+2 filas ocultas arriba), bolsa de 7 piezas,
/// pieza fantasma, guardar pieza, caída suave y rápida, niveles cada 10 líneas.
@MainActor
final class BloquesEngine: SoloArcadeEngine {
    nonisolated static let columns = 10
    nonisolated static let visibleRows = 20
    nonisolated static let hiddenRows = 2
    nonisolated static var rows: Int { visibleRows + hiddenRows }
    nonisolated static let cell: CGFloat = 30
    nonisolated static let panelWidth: CGFloat = 132
    /// Puntos por 1, 2, 3 y 4 líneas (se multiplican por el nivel).
    nonisolated static let lineScores = [0, 100, 300, 500, 800]

    let fieldSize = CGSize(width: BloquesEngine.cell * CGFloat(BloquesEngine.columns) + BloquesEngine.panelWidth, height: BloquesEngine.cell * CGFloat(BloquesEngine.visibleRows))

    /// `board[y][x]`, y = 0 es la fila oculta de arriba.
    private(set) var board: [[BloquesKind?]]
    private(set) var current: BloquesPiece?
    private(set) var queue: [BloquesKind] = []
    private(set) var holdKind: BloquesKind?
    private var holdUsed = false
    private(set) var score = 0
    private(set) var lines = 0
    private(set) var level = 1
    private(set) var isOver = false

    private var rng: SoloArcadeRandom
    private var bag: [BloquesKind] = []
    private var gravityTimer = 0.0
    private var lockTimer: Double?
    private var lockResets = 0
    private var softDrop = false
    private var horizontal: SoloArcadeButton?
    private var repeatTimer = 0.0
    private var clearingRows: [Int] = []
    private var clearTimer = 0.0
    private var time = 0.0
    private var banner: (text: String, until: Double)?
    private var lastClearText: String?

    init(seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        rng = SoloArcadeRandom(seed: seed)
        board = Array(repeating: Array(repeating: nil, count: Self.columns), count: Self.rows)
        refillQueue()
        banner = ("¡A jugar!", 1.0)
    }

    var hudItems: [SoloArcadeHUDItem] {
        [
            SoloArcadeHUDItem(title: "Nivel", value: "\(level)"),
            SoloArcadeHUDItem(title: "Líneas", value: "\(lines)"),
        ]
    }

    /// Segundos por fila según el nivel.
    var gravityInterval: Double {
        max(0.045, 0.85 * pow(0.82, Double(level - 1)))
    }

    // MARK: Ciclo

    func update(dt: Double) {
        time += dt
        guard !isOver else { return }

        if !clearingRows.isEmpty {
            clearTimer -= dt
            if clearTimer <= 0 { finishClear() }
            return
        }
        guard current != nil else {
            spawn()
            return
        }

        autoRepeat(dt)

        let interval = softDrop ? min(0.035, gravityInterval) : gravityInterval
        gravityTimer += dt
        while gravityTimer >= interval {
            gravityTimer -= interval
            if tryMove(0, 1) {
                if softDrop { score += 1 }
            } else {
                gravityTimer = 0
                break
            }
        }

        if isGrounded {
            lockTimer = (lockTimer ?? 0) + dt
            if let lockTimer, lockTimer >= 0.5 { lock() }
        } else {
            lockTimer = nil
        }
    }

    private func autoRepeat(_ dt: Double) {
        guard let horizontal else { return }
        repeatTimer -= dt
        while repeatTimer <= 0 {
            _ = tryMove(horizontal == .left ? -1 : 1, 0)
            repeatTimer += 0.05
        }
    }

    // MARK: Controles

    func press(_ button: SoloArcadeButton) {
        guard !isOver else { return }
        switch button {
        case .left, .right:
            horizontal = button
            _ = tryMove(button == .left ? -1 : 1, 0)
            repeatTimer = 0.17
        case .down:
            softDrop = true
        case .up:
            hardDrop()
        case .action:
            rotate(1)
        case .special:
            hold()
        }
    }

    func release(_ button: SoloArcadeButton) {
        switch button {
        case .left, .right:
            if horizontal == button { horizontal = nil }
        case .down:
            softDrop = false
        default:
            break
        }
    }

    func fieldTap() { rotate(1) }

    func fieldSwipe(_ direction: SoloArcadeButton) {
        guard !isOver else { return }
        switch direction {
        case .left: _ = tryMove(-1, 0)
        case .right: _ = tryMove(1, 0)
        case .down: hardDrop()
        case .up: hold()
        default: break
        }
    }

    // MARK: Reglas

    func isValid(_ piece: BloquesPiece) -> Bool {
        for c in piece.cells {
            guard c.x >= 0, c.x < Self.columns, c.y < Self.rows else { return false }
            if c.y >= 0, board[c.y][c.x] != nil { return false }
        }
        return true
    }

    private var isGrounded: Bool {
        guard let current else { return false }
        return !isValid(current.moved(0, 1))
    }

    @discardableResult
    func tryMove(_ dx: Int, _ dy: Int) -> Bool {
        guard let current, clearingRows.isEmpty else { return false }
        let moved = current.moved(dx, dy)
        guard isValid(moved) else { return false }
        self.current = moved
        if dx != 0 { touchLock() }
        if dy > 0 { lockTimer = nil }
        return true
    }

    /// Mover o girar sobre el piso reinicia la espera para fijar (máx. 15 veces).
    private func touchLock() {
        if lockTimer != nil, lockResets < 15 {
            lockTimer = 0
            lockResets += 1
        }
    }

    func rotate(_ direction: Int) {
        guard let current, clearingRows.isEmpty, !isOver, current.kind != .o else { return }
        var rotated = current
        rotated.rotation = (current.rotation + direction + 4) % 4
        let kicks = [(0, 0), (-1, 0), (1, 0), (0, -1), (-2, 0), (2, 0), (0, -2)]
        for (dx, dy) in kicks {
            let candidate = rotated.moved(dx, dy)
            if isValid(candidate) {
                self.current = candidate
                touchLock()
                Haptics.selection()
                return
            }
        }
    }

    func dropDistance(_ piece: BloquesPiece) -> Int {
        var d = 0
        while isValid(piece.moved(0, d + 1)) { d += 1 }
        return d
    }

    func hardDrop() {
        guard let current, clearingRows.isEmpty, !isOver else { return }
        let d = dropDistance(current)
        self.current = current.moved(0, d)
        score += d * 2
        Haptics.hit()
        lock()
    }

    private func hold() {
        guard let current, !holdUsed, clearingRows.isEmpty, !isOver else { return }
        holdUsed = true
        let previous = holdKind
        holdKind = current.kind
        self.current = nil
        if let previous {
            place(previous)
        } else {
            spawn()
        }
        holdUsed = true
        Haptics.selection()
    }

    private func lock() {
        guard let current else { return }
        for c in current.cells where c.y >= 0 {
            board[c.y][c.x] = current.kind
        }
        self.current = nil
        lockTimer = nil
        lockResets = 0
        holdUsed = false

        if current.cells.allSatisfy({ $0.y < Self.hiddenRows }) {
            gameOver()
            return
        }

        let full = (0..<Self.rows).filter { y in board[y].allSatisfy { $0 != nil } }
        if full.isEmpty {
            spawn()
        } else {
            clearingRows = full
            clearTimer = 0.28
            let n = min(full.count, 4)
            score += Self.lineScores[n] * level
            lines += full.count
            let newLevel = lines / 10 + 1
            if newLevel > level {
                level = newLevel
                banner = ("¡Nivel \(level)!", time + 1.4)
            } else if n == 4 {
                banner = ("¡Cuádruple!", time + 1.2)
            }
            if n >= 3 { Haptics.success() } else { Haptics.thud() }
        }
    }

    private func finishClear() {
        let rows = Set(clearingRows)
        var kept = board.enumerated().filter { !rows.contains($0.offset) }.map(\.element)
        while kept.count < Self.rows {
            kept.insert(Array(repeating: nil, count: Self.columns), at: 0)
        }
        board = kept
        clearingRows = []
        spawn()
    }

    private func refillQueue() {
        while queue.count < 4 {
            if bag.isEmpty { bag = BloquesKind.allCases.shuffled(using: &rng) }
            queue.append(bag.removeLast())
        }
    }

    func spawn() {
        let kind = queue.removeFirst()
        refillQueue()
        place(kind)
    }

    private func place(_ kind: BloquesKind) {
        let piece = BloquesPiece(kind: kind, x: kind == .o ? 4 : 3, y: 1)
        gravityTimer = 0
        lockTimer = nil
        lockResets = 0
        if isValid(piece) {
            current = piece
        } else {
            current = piece
            gameOver()
        }
    }

    private func gameOver() {
        guard !isOver else { return }
        isOver = true
        horizontal = nil
        softDrop = false
        banner = ("Fin del juego", .infinity)
        Haptics.error()
    }

    /// Solo para pruebas: reemplaza el tablero y la pieza actual.
    func load(board: [[BloquesKind?]], current: BloquesPiece?) {
        self.board = board
        self.current = current
        clearingRows = []
    }

    /// Solo para pruebas: completa la limpieza de filas sin esperar la animación.
    func finishPendingClear() {
        if !clearingRows.isEmpty { finishClear() }
    }

    // MARK: Dibujo

    func draw(_ ctx: GraphicsContext) {
        let cell = Self.cell
        let boardRect = CGRect(x: 0, y: 0, width: cell * CGFloat(Self.columns), height: cell * CGFloat(Self.visibleRows))

        // Fondo
        ctx.fill(Path(CGRect(origin: .zero, size: fieldSize)), with: .color(Color(hex: 0x0A0E26)))
        ctx.fill(
            Path(boardRect),
            with: .linearGradient(
                Gradient(colors: [Color(hex: 0x121A44), Color(hex: 0x0B0F2C)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: boardRect.maxY)
            )
        )
        var grid = Path()
        for x in 1..<Self.columns {
            grid.move(to: CGPoint(x: CGFloat(x) * cell, y: 0))
            grid.addLine(to: CGPoint(x: CGFloat(x) * cell, y: boardRect.maxY))
        }
        for y in 1..<Self.visibleRows {
            grid.move(to: CGPoint(x: 0, y: CGFloat(y) * cell))
            grid.addLine(to: CGPoint(x: boardRect.maxX, y: CGFloat(y) * cell))
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.05)), lineWidth: 1)

        // Tablero
        let flashing = Set(clearingRows)
        for y in Self.hiddenRows..<Self.rows {
            for x in 0..<Self.columns {
                guard let kind = board[y][x] else { continue }
                let rect = cellRect(x, y)
                if flashing.contains(y) {
                    let t = max(0, clearTimer / 0.28)
                    drawBlock(ctx, rect, color: .white, alpha: 0.5 + 0.5 * t)
                } else {
                    drawBlock(ctx, rect, color: isOver ? Color(hex: 0x5A6080) : kind.color)
                }
            }
        }

        // Fantasma y pieza actual
        if let current, !isOver {
            let ghost = current.moved(0, dropDistance(current))
            for c in ghost.cells where c.y >= Self.hiddenRows {
                let r = cellRect(c.x, c.y).insetBy(dx: 2, dy: 2)
                ctx.stroke(Path(roundedRect: r, cornerRadius: 5), with: .color(current.kind.color.opacity(0.45)), lineWidth: 2)
            }
            for c in current.cells where c.y >= Self.hiddenRows {
                drawBlock(ctx, cellRect(c.x, c.y), color: current.kind.color)
            }
        }

        ctx.stroke(Path(boardRect.insetBy(dx: 1, dy: 1)), with: .color(.white.opacity(0.18)), lineWidth: 2)

        // Panel: siguientes y guardada
        let px = boardRect.maxX + 12
        let pw = Self.panelWidth - 20
        label(ctx, "SIGUE", at: CGPoint(x: px + pw / 2, y: 18))
        let queueBoxes: [(CGRect, CGFloat)] = [
            (CGRect(x: px, y: 32, width: pw, height: 80), 22),
            (CGRect(x: px, y: 120, width: pw, height: 64), 16),
            (CGRect(x: px, y: 192, width: pw, height: 64), 16),
        ]
        for (k, kind) in queue.prefix(3).enumerated() {
            let (box, size) = queueBoxes[k]
            if k == 0 { ctx.fill(Path(roundedRect: box, cornerRadius: 12), with: .color(.white.opacity(0.05))) }
            drawMini(ctx, kind, in: box, cell: size, alpha: k == 0 ? 1 : 0.65)
        }
        label(ctx, "GUARDADA", at: CGPoint(x: px + pw / 2, y: 300))
        let holdBox = CGRect(x: px, y: 314, width: pw, height: 80)
        ctx.fill(Path(roundedRect: holdBox, cornerRadius: 12), with: .color(.white.opacity(0.05)))
        if let holdKind {
            drawMini(ctx, holdKind, in: holdBox, cell: 20, alpha: holdUsed ? 0.4 : 1)
        } else {
            ctx.draw(
                Text("Desliza ↑").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.3)),
                at: CGPoint(x: holdBox.midX, y: holdBox.midY)
            )
        }

        // Rótulos
        if let banner, time < banner.until {
            SoloArcadeDraw.banner(
                ctx, at: CGPoint(x: boardRect.midX, y: boardRect.midY - 30),
                title: banner.text, size: isOver ? 34 : 30,
                color: isOver ? Color(hex: 0xFF4D5E) : Theme.accent
            )
        }
    }

    private func cellRect(_ x: Int, _ y: Int) -> CGRect {
        CGRect(x: CGFloat(x) * Self.cell, y: CGFloat(y - Self.hiddenRows) * Self.cell, width: Self.cell, height: Self.cell)
    }

    private func label(_ ctx: GraphicsContext, _ text: String, at p: CGPoint) {
        ctx.draw(
            Text(text).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.55)),
            at: p
        )
    }

    private func drawBlock(_ ctx: GraphicsContext, _ rect: CGRect, color: Color, alpha: Double = 1) {
        let r = rect.insetBy(dx: 1.5, dy: 1.5)
        let path = Path(roundedRect: r, cornerRadius: 6)
        ctx.fill(
            path,
            with: .linearGradient(
                Gradient(colors: [color.opacity(alpha), color.opacity(alpha * 0.72)]),
                startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)
            )
        )
        let shine = Path(roundedRect: CGRect(x: r.minX + 4, y: r.minY + 3, width: r.width - 8, height: r.height * 0.28), cornerRadius: 3)
        ctx.fill(shine, with: .color(.white.opacity(0.28 * alpha)))
        ctx.stroke(path, with: .color(.black.opacity(0.25 * alpha)), lineWidth: 1)
    }

    private func drawMini(_ ctx: GraphicsContext, _ kind: BloquesKind, in box: CGRect, cell: CGFloat, alpha: Double) {
        let cells = kind.cells(rotation: 0)
        let minX = cells.map(\.x).min() ?? 0, maxX = cells.map(\.x).max() ?? 0
        let minY = cells.map(\.y).min() ?? 0, maxY = cells.map(\.y).max() ?? 0
        let w = CGFloat(maxX - minX + 1) * cell, h = CGFloat(maxY - minY + 1) * cell
        let ox = box.midX - w / 2, oy = box.midY - h / 2
        for c in cells {
            let rect = CGRect(x: ox + CGFloat(c.x - minX) * cell, y: oy + CGFloat(c.y - minY) * cell, width: cell, height: cell)
            drawBlock(ctx, rect, color: kind.color, alpha: alpha)
        }
    }
}
