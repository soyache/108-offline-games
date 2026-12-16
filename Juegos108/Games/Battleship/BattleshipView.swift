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
        self.grids = session.players.map { _ in BattleshipGrid.random() }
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

    func start() { scheduleBotIfNeeded() }

    // MARK: Colocación

    func shuffle() {
        guard case .placing(let p) = phase else { return }
        grids[p] = BattleshipGrid.random()
        Haptics.selection()
    }

    func confirmPlacement() {
        guard case .placing = phase else { return }
        Haptics.hit()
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
        guard !grids[1 - current].shots.contains(cell) else { Haptics.error(); return }
        fire(at: cell)
    }

    private func fire(at cell: Int) {
        let target = 1 - current
        guard let result = grids[target].fire(at: cell) else { return }
        lastShot = (cell, result)
        switch result {
        case .miss: Haptics.tap()
        case .hit: Haptics.hit()
        case .sunk: Haptics.thud()
        }
        if grids[target].allSunk {
            phase = .over
            let winner = current
            let scores = grids.map(\.shipsAfloat)
            Task {
                try? await Task.sleep(for: .milliseconds(1400))
                session.finish(winner: winner, scores: scores)
            }
            return
        }
        isResolving = true
        Task {
            try? await Task.sleep(for: .milliseconds(currentIsBot ? 900 : 1100))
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
            try? await Task.sleep(for: .milliseconds(Int.random(in: 600...900)))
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
                .padding(.top, 44)
            }

            if let p = game.curtainFor {
                BattleshipCurtain(player: session.players[p], placing: game.phase != .battle) {
                    withAnimation(.spring(duration: 0.35)) { game.liftCurtain() }
                }
                .transition(.opacity)
                .zIndex(5)
            }
        }
        .animation(.spring(duration: 0.35), value: game.curtainFor)
        .onAppear { game.start() }
    }

    private var message: String {
        switch game.phase {
        case .placing(let p):
            return "\(session.players[p].name), acomoda tu flota"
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

    var body: some View {
        VStack(spacing: 14) {
            Text("Tu flota")
                .font(Theme.titleFont(22))
                .foregroundStyle(.white)
            BattleshipSeaView(
                grid: game.grids[player],
                color: game.session.players[player].color,
                revealShips: true
            )
            .animation(.spring(duration: 0.35), value: game.grids[player])
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(duration: 0.35)) { game.shuffle() }
                } label: {
                    Label("Reacomodar", systemImage: "shuffle")
                }
                .buttonStyle(SecondaryButtonStyle())
                Button {
                    withAnimation(.spring(duration: 0.35)) { game.confirmPlacement() }
                } label: {
                    Label("¡Listo!", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryButtonStyle(color: game.session.players[player].color))
            }
            .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct BattleshipBattleView: View {
    let game: BattleshipGame

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height * 1.25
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
                        onTap: { game.tap($0) }
                    )
                }
                .layoutPriority(1)
                labeled("Tu flota") {
                    BattleshipSeaView(
                        grid: game.grids[game.viewer],
                        color: game.session.players[game.viewer].color,
                        revealShips: true,
                        lastShot: game.current != game.viewer ? game.lastShot?.cell : nil
                    )
                }
                .frame(maxWidth: wide ? proxy.size.width * 0.34 : .infinity,
                       maxHeight: wide ? .infinity : proxy.size.height * 0.3)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(.subheadline, design: .rounded).weight(.heavy))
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
    var onTap: ((Int) -> Void)? = nil

    private let n = BattleshipGrid.size

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let cell = side / CGFloat(n)
            Canvas { ctx, _ in
                draw(&ctx, cell: cell)
            }
            .frame(width: side, height: side)
            .background(
                LinearGradient(colors: [Color(hex: 0x0F5E9C), Color(hex: 0x0A3D6B)], startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.2)))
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
            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(revealShips ? "Tu flota" : "Mar rival")
        .accessibilityValue("\(grid.shipsAfloat) barcos a flote")
    }

    private func draw(_ ctx: inout GraphicsContext, cell: CGFloat) {
        // Cuadrícula
        var lines = Path()
        for i in 1..<n {
            let v = cell * CGFloat(i)
            lines.move(to: CGPoint(x: v, y: 0)); lines.addLine(to: CGPoint(x: v, y: cell * CGFloat(n)))
            lines.move(to: CGPoint(x: 0, y: v)); lines.addLine(to: CGPoint(x: cell * CGFloat(n), y: v))
        }
        ctx.stroke(lines, with: .color(.white.opacity(0.12)), lineWidth: 1)

        // Barcos: siempre los hundidos; todos si se revelan.
        for i in grid.ships.indices where revealShips || grid.isSunk(i) {
            let ship = grid.ships[i]
            let first = ship.cells[0], last = ship.cells[ship.cells.count - 1]
            let rect = CGRect(
                x: CGFloat(first % n) * cell, y: CGFloat(first / n) * cell,
                width: CGFloat(last % n - first % n + 1) * cell, height: CGFloat(last / n - first / n + 1) * cell
            ).insetBy(dx: cell * 0.12, dy: cell * 0.12)
            let hull = Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2)
            let sunk = grid.isSunk(i)
            ctx.fill(hull, with: .color(sunk ? Color(hex: 0x3A3F4B) : Color(hex: 0xB7C3D0)))
            ctx.stroke(hull, with: .color(sunk ? .black.opacity(0.4) : color), lineWidth: 2)
        }

        // Disparos
        for shot in grid.shots {
            let center = CGPoint(x: (CGFloat(shot % n) + 0.5) * cell, y: (CGFloat(shot / n) + 0.5) * cell)
            if grid.shipIndex(at: shot) != nil {
                let r = cell * 0.3
                let flame = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                ctx.fill(flame, with: .color(Color(hex: 0xFF4D3D)))
                var x = Path()
                let k = cell * 0.18
                x.move(to: CGPoint(x: center.x - k, y: center.y - k)); x.addLine(to: CGPoint(x: center.x + k, y: center.y + k))
                x.move(to: CGPoint(x: center.x + k, y: center.y - k)); x.addLine(to: CGPoint(x: center.x - k, y: center.y + k))
                ctx.stroke(x, with: .color(.white), style: StrokeStyle(lineWidth: max(1.5, cell * 0.07), lineCap: .round))
            } else {
                let r = cell * 0.12
                ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(0.75)))
            }
        }
    }
}

/// Onda expansiva sobre el último disparo.
struct BattleshipSplash: View {
    let isHit: Bool
    @State private var grow = false

    var body: some View {
        Circle()
            .strokeBorder(isHit ? Color(hex: 0xFFB13D) : .white, lineWidth: 3)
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
            LinearGradient(colors: [Color(hex: 0x0A3D6B), Color(hex: 0x06192E)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                PlayerAvatar(player: player, size: 84)
                Text("Pasa el teléfono a")
                    .font(.headline)
                    .foregroundStyle(Theme.secondaryText)
                Text(player.name)
                    .font(Theme.titleFont(36))
                    .foregroundStyle(player.color)
                Text(placing ? "Acomoda tu flota sin que el otro mire." : "Es tu turno de disparar.")
                    .font(.subheadline.weight(.semibold))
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
