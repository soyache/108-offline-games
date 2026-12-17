import SwiftUI

/// Estado de una partida de Blackjack: dos jugadores contra la casa, al mismo tiempo.
@MainActor
@Observable
final class BlackjackGame {
    enum Phase: Equatable {
        /// Cada quien apuesta en secreto.
        case betting
        case dealing
        /// Los dos piden o se plantan, cada uno a su ritmo.
        case playing
        case dealer
        case settled
        case over
    }

    let session: GameSession
    private(set) var table: BlackjackTable
    private(set) var phase: Phase = .betting
    /// Apuestas elegidas en esta mano; se revelan al repartir.
    private(set) var pendingBets: [Int?] = [nil, nil]
    @ObservationIgnored private var botThinking = [false, false]

    init(session: GameSession) {
        self.session = session
        // El azar del sistema: sin semilla, nadie puede predecir el orden de las cartas.
        var rng = SystemRandomNumberGenerator()
        table = BlackjackTable(using: &rng)
    }

    /// La única persona cuando se juega contra el bot (sus botones pueden ir en la barra del Duo).
    var soloHuman: Int? {
        guard session.hasBot else { return nil }
        return session.players.firstIndex(where: \.isHuman)
    }

    func start() { botBets() }

    // MARK: Apuestas

    func placeBet(_ amount: Int, for player: Int) {
        guard phase == .betting, pendingBets[player] == nil, session.players[player].isHuman,
              table.allowedBets(for: player).contains(amount) else { return }
        pendingBets[player] = amount
        Haptics.tap()
        Sonido.play(.fichas, notas: player * 4)
        checkBets()
    }

    private func botBets() {
        for i in 0..<2 {
            guard let d = session.players[i].botDifficulty else { continue }
            var rng = SystemRandomNumberGenerator()
            let amount = BlackjackAI.bet(
                difficulty: d, chips: table.chips[i], rivalChips: table.chips[1 - i],
                handsLeft: table.handsLeft, trueCount: table.trueCount, using: &rng
            )
            Task {
                guard await session.wait(.milliseconds(Int.random(in: 500...1100))) else { return }
                guard phase == .betting, pendingBets[i] == nil else { return }
                pendingBets[i] = amount
                Sonido.play(.fichas, notas: i * 4, volumen: 0.7)
                checkBets()
            }
        }
    }

    private func checkBets() {
        guard let a = pendingBets[0], let b = pendingBets[1] else { return }
        var rng = SystemRandomNumberGenerator()
        table.beginHand(bets: [a, b], using: &rng)
        phase = .dealing
        Task {
            for (k, seat) in BlackjackTable.openingOrder.enumerated() {
                guard await session.wait(.milliseconds(k == 0 ? 350 : 260)) else { return }
                var rng = SystemRandomNumberGenerator()
                table.deal(to: seat, using: &rng)
                Haptics.selection()
                Sonido.play(.carta, notas: k)
            }
            table.closeNaturals()
            for i in 0..<2 where table.hands[i].isBlackjack {
                Haptics.success()
                Sonido.play(.veintiuno)
                Impacto.golpe(.medio, color: session.players[i].color)
            }
            phase = .playing
            afterAction()
        }
    }

    // MARK: Jugadas

    func act(_ action: BlackjackAction, player: Int) {
        guard session.players[player].isHuman else { return }
        perform(action, player: player)
    }

    private func perform(_ action: BlackjackAction, player i: Int) {
        guard phase == .playing, table.canAct(i) else { return }
        let color = session.players[i].color
        var rng = SystemRandomNumberGenerator()
        let doubling = action == .double && table.canDouble(i)
        table.apply(action, player: i, using: &rng)
        let hand = table.hands[i]
        switch action {
        case .stand:
            Haptics.tap()
            Sonido.play(.seleccion)
        case .hit, .double:
            if doubling { Sonido.play(.fichas, notas: 5) }
            Haptics.selection()
            Sonido.play(.carta, notas: hand.cards.count)
        }
        if hand.isBust {
            Haptics.error()
            Sonido.play(.caida)
            Impacto.golpe(.leve, color: color)
        } else if hand.total == 21 {
            Haptics.hit()
            Sonido.play(.par)
        }
        afterAction()
    }

    private func afterAction() {
        guard phase == .playing else { return }
        if table.playersDone { dealerTurn() } else { runBots() }
    }

    private func runBots() {
        for i in 0..<2 {
            guard let d = session.players[i].botDifficulty, table.canAct(i), !botThinking[i],
                  let up = table.dealer.cards.first else { continue }
            botThinking[i] = true
            Task {
                guard await session.wait(.milliseconds(Int.random(in: 650...1050))) else { return }
                botThinking[i] = false
                guard phase == .playing, table.canAct(i) else { return }
                var rng = SystemRandomNumberGenerator()
                let action = BlackjackAI.action(
                    difficulty: d, hand: table.hands[i], dealerUp: up, canDouble: table.canDouble(i), using: &rng
                )
                perform(action, player: i)
            }
        }
    }

    func isThinking(_ player: Int) -> Bool {
        session.players[player].isBot && phase == .playing && table.canAct(player)
    }

    // MARK: La casa y el pago

    private func dealerTurn() {
        phase = .dealer
        Task {
            while table.dealerShouldDraw {
                guard await session.wait(.milliseconds(650)) else { return }
                var rng = SystemRandomNumberGenerator()
                table.deal(to: .dealer, using: &rng)
                Haptics.selection()
                Sonido.play(.carta, notas: -3)
            }
            if table.dealer.isBust {
                Sonido.play(.caida)
                Impacto.golpe(.medio, color: Arcade.green)
            }
            guard await session.wait(.milliseconds(450)) else { return }
            settle()
        }
    }

    private func settle() {
        let results = table.settle()
        phase = .settled
        let best = results.map(\.delta).max() ?? 0
        if results.contains(where: { if case .blackjack = $0 { true } else { false } }) {
            Sonido.play(.veintiuno)
        } else if best > 0 {
            Sonido.play(.moneda)
        } else if best == 0 {
            Sonido.play(.pared)
        } else {
            Sonido.play(.error)
        }
        if best > 0, let w = results.firstIndex(where: { $0.delta == best }) {
            Haptics.success()
            Impacto.golpe(.medio, color: session.players[w].color)
        } else {
            Haptics.thud()
        }
        Task {
            guard await session.wait(.milliseconds(2400)) else { return }
            if table.isMatchOver {
                phase = .over
                if let leader = table.leader {
                    session.finish(winner: leader, scores: table.chips)
                } else {
                    session.finishDraw(scores: table.chips)
                }
            } else {
                pendingBets = [nil, nil]
                phase = .betting
                botBets()
            }
        }
    }

    // MARK: Barra del Duo

    /// Botones de la única persona (contra el bot) para la barra lateral del Duo plegado.
    var barraActions: [AccionBarra] {
        guard let me = soloHuman else { return [] }
        let color = session.players[me].color
        switch phase {
        case .betting where pendingBets[me] == nil:
            let allowed = table.allowedBets(for: me)
            return BlackjackTable.betSizes.map { amount in
                AccionBarra(titulo: "Apostar \(amount)", simbolo: "circle.circle.fill", corto: "\(amount)", color: color,
                            habilitado: allowed.contains(amount)) { [weak self] in self?.placeBet(amount, for: me) }
            }
        case .playing where table.canAct(me):
            return [
                AccionBarra(titulo: "Pedir", simbolo: "plus.rectangle.fill", color: color) { [weak self] in self?.act(.hit, player: me) },
                AccionBarra(titulo: "Plantarse", simbolo: "hand.raised.fill", corto: "Basta", color: color) { [weak self] in self?.act(.stand, player: me) },
                AccionBarra(titulo: "Doblar", simbolo: "multiply.circle.fill", corto: "x2", color: color,
                            habilitado: table.canDouble(me)) { [weak self] in self?.act(.double, player: me) },
            ]
        default:
            return []
        }
    }
}

struct BlackjackView: View {
    let session: GameSession
    @State private var game: BlackjackGame
    @Environment(\.barraLateral) private var barraLateral

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: BlackjackGame(session: session))
    }

    var body: some View {
        FaceOffLayout(sceneFraction: 0.26, wideSceneFraction: 0.3, entreDosPersonas: session.esEntreDosPersonas) { i in
            BlackjackPanel(game: game, player: i, controlsInBar: barraLateral && game.soloHuman == i)
        } scene: {
            BlackjackDealerScene(game: game)
        }
        .barraDuo(game.barraActions)
        .onAppear { game.start() }
    }
}

// MARK: - Panel de cada jugador

private struct BlackjackPanel: View {
    let game: BlackjackGame
    let player: Int
    /// Sus botones están en la barra lateral del Duo plegado.
    let controlsInBar: Bool

    private var me: Player { game.session.players[player] }
    private var table: BlackjackTable { game.table }
    private var hand: BlackjackHand { table.hands[player] }

    private var isActive: Bool {
        switch game.phase {
        case .betting: game.pendingBets[player] == nil
        case .playing: table.canAct(player)
        default: false
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            GeometryReader { proxy in
                cards(in: proxy.size)
            }
            .frame(minHeight: 40)
            controls
                .frame(height: 54)
        }
        .padding(10)
        .frame(maxWidth: 560, maxHeight: .infinity)
        .arcadeFrame(isActive ? me.color : Arcade.darkGray, lineWidth: 4)
        .frame(maxWidth: .infinity)
    }

    // MARK: Encabezado

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                identity
                Spacer(minLength: 4)
                purse
            }
            .frame(idealWidth: 280, maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) { identity }
                purse
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var identity: some View {
        PlayerAvatar(player: me, size: 34)
        VStack(alignment: .leading, spacing: 2) {
            Text(me.name)
                .font(Arcade.font(17))
                .foregroundStyle(me.color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("Serie: \(game.session.seriesWins[player])")
                .font(Arcade.font(10))
                .foregroundStyle(Theme.secondaryText)
        }
    }

    /// Fichas y apuesta. La apuesta es secreta hasta que se reparte.
    private var purse: some View {
        HStack(spacing: 10) {
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(table.chips[player])")
                    .font(Arcade.font(20))
                    .foregroundStyle(Arcade.yellow)
                Text("Fichas").font(Arcade.font(10)).foregroundStyle(Theme.secondaryText)
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(betText)
                    .font(Arcade.font(20))
                    .foregroundStyle(.white)
                Text(table.doubled[player] && game.phase != .betting ? "Doblada" : "Apuesta")
                    .font(Arcade.font(10)).foregroundStyle(Theme.secondaryText)
            }
            .frame(minWidth: 52, alignment: .trailing)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var betText: String {
        switch game.phase {
        case .betting: game.pendingBets[player] == nil ? "—" : "?"
        case .over: "—"
        default: "\(table.bets[player])"
        }
    }

    // MARK: Cartas

    @ViewBuilder private func cards(in size: CGSize) -> some View {
        let badge: CGFloat = 64
        let cardH = max(30, min(size.height, (size.width - badge - 10) * 0.9))
        HStack(spacing: 10) {
            BlackjackHandView(cards: hand.cards, cardHeight: cardH, maxWidth: max(cardH / 1.4, size.width - badge - 10))
                .frame(maxWidth: .infinity, alignment: .leading)
            totalBadge.frame(width: badge)
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if game.phase == .settled, let r = table.results[player], r.isWin {
                EstallidoView(color: me.color, cantidad: 30, alcance: size.height)
                    .id(table.handNumber)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private var totalBadge: some View {
        if !hand.cards.isEmpty {
            let color: Color = hand.isBust ? Arcade.red : hand.isBlackjack ? Arcade.yellow : .white
            VStack(spacing: 2) {
                Text(hand.totalText)
                    .font(Arcade.font(hand.totalText.count > 2 ? 13 : 20))
                    .foregroundStyle(color)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if hand.isBlackjack { Text("BJ").font(Arcade.font(10)).foregroundStyle(Arcade.yellow) }
            }
            .frame(width: 60, height: 48)
            .arcadeFrame(color)
            .accessibilityLabel("Suma \(hand.total)")
        }
    }

    // MARK: Botones y avisos

    @ViewBuilder private var controls: some View {
        switch game.phase {
        case .betting:
            if game.pendingBets[player] != nil {
                status(me.isBot ? "¡Listo!" : "Apuesta lista. ¡Shh!", color: .white)
            } else if me.isBot {
                status("Pensando…", color: Theme.secondaryText)
            } else if controlsInBar {
                status("Apuesta en la barra", color: me.color)
            } else {
                HStack(spacing: 8) {
                    ForEach(BlackjackTable.betSizes, id: \.self) { amount in
                        let ok = table.allowedBets(for: player).contains(amount)
                        Button("\(amount)") { game.placeBet(amount, for: player) }
                            .buttonStyle(SecondaryButtonStyle(color: me.color))
                            .disabled(!ok)
                            .opacity(ok ? 1 : 0.35)
                            .accessibilityLabel("Apostar \(amount)")
                    }
                }
            }
        case .dealing:
            status("Repartiendo…", color: Theme.secondaryText)
        case .playing:
            if table.canAct(player) && me.isHuman && !controlsInBar {
                HStack(spacing: 6) {
                    Button("Pedir") { game.act(.hit, player: player) }
                        .buttonStyle(SecondaryButtonStyle(color: me.color))
                    Button("Basta") { game.act(.stand, player: player) }
                        .buttonStyle(SecondaryButtonStyle(color: me.color))
                        .accessibilityLabel("Plantarse")
                    Button("x2") { game.act(.double, player: player) }
                        .buttonStyle(SecondaryButtonStyle(color: Arcade.yellow))
                        .disabled(!table.canDouble(player))
                        .opacity(table.canDouble(player) ? 1 : 0.35)
                        .accessibilityLabel("Doblar la apuesta")
                }
            } else if table.canAct(player) && me.isHuman {
                status("¿Pides o te plantas?", color: me.color)
            } else {
                handStatus
            }
        case .dealer:
            handStatus
        case .settled:
            if let r = table.results[player] {
                HStack(spacing: 10) {
                    Text(r.title)
                        .font(Arcade.font(17))
                        .foregroundStyle(r.isWin ? Arcade.yellow : .white)
                    Text(r.delta > 0 ? "+\(r.delta)" : r.delta < 0 ? "\(r.delta)" : "±0")
                        .font(Arcade.font(20))
                        .foregroundStyle(r.delta > 0 ? Arcade.green : r.delta < 0 ? Arcade.red : Arcade.gray)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .over:
            status("Terminaste con \(table.chips[player]) fichas", color: .white)
        }
    }

    @ViewBuilder private var handStatus: some View {
        if game.isThinking(player) {
            status("Pensando…", color: Theme.secondaryText)
        } else if hand.isBust {
            status("¡Te pasaste!", color: Arcade.red)
        } else if hand.isBlackjack {
            status("¡Blackjack!", color: Arcade.yellow)
        } else {
            status("Te plantaste con \(hand.total)", color: .white)
        }
    }

    private func status(_ text: String, color: Color) -> some View {
        Text(text)
            .font(Arcade.font(17))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - La casa

/// Centro de la mesa: el paño verde con las cartas de la casa y la mano en juego.
private struct BlackjackDealerScene: View {
    let game: BlackjackGame

    private var dealer: BlackjackHand { game.table.dealer }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= proxy.size.height
            ZStack {
                Rectangle()
                    .fill(Arcade.darkGreen)
                    .overlay(Rectangle().strokeBorder(Arcade.green, lineWidth: 3))
                    .padding(6)
                if wide {
                    // Todo centrado en el paño: letrero, cartas y suma.
                    HStack(spacing: 16) {
                        labels.frame(width: min(150, proxy.size.width * 0.3))
                        BlackjackHandView(cards: dealer.cards, cardHeight: max(30, proxy.size.height - 40), maxWidth: proxy.size.width * 0.42)
                        totalBox.frame(width: 64)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                } else {
                    VStack(spacing: 10) {
                        labels
                        let cardW = max(24, proxy.size.width - 40)
                        BlackjackHandView(cards: dealer.cards, cardHeight: min(cardW * 1.4, proxy.size.height * 0.4), maxWidth: proxy.size.width - 28)
                        totalBox
                    }
                    .padding(.vertical, 18)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var labels: some View {
        VStack(spacing: 4) {
            Text("La casa")
                .font(Arcade.font(17))
                .foregroundStyle(Arcade.yellow)
            Text("Mano \(max(1, game.table.handNumber))/\(BlackjackTable.handsPerMatch)")
                .font(Arcade.font(10))
                .foregroundStyle(.white)
            Text(note)
                .font(Arcade.font(10))
                .foregroundStyle(Arcade.green)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
        }
    }

    private var note: String {
        switch game.phase {
        case .betting: "¡Hagan sus apuestas!"
        case .dealer: "Pide hasta 16"
        case .settled: dealer.isBust ? "¡Se pasó!" : dealer.isBlackjack ? "¡Blackjack!" : "Se planta"
        default: "Se planta en 17"
        }
    }

    @ViewBuilder private var totalBox: some View {
        if !dealer.cards.isEmpty {
            let color: Color = dealer.isBust ? Arcade.red : .white
            Text(dealer.totalText)
                .font(Arcade.font(dealer.totalText.count > 2 ? 13 : 20))
                .foregroundStyle(color)
                .frame(width: 60, height: 44)
                .arcadeFrame(color, fill: .black)
                .accessibilityLabel("La casa suma \(dealer.total)")
        }
    }
}

// MARK: - Cartas

/// Una mano en abanico: si no caben, las cartas se enciman.
struct BlackjackHandView: View {
    let cards: [BlackjackCard]
    let cardHeight: CGFloat
    let maxWidth: CGFloat

    var body: some View {
        let h = max(20, cardHeight)
        let w = h / 1.4
        let n = cards.count
        let step = n > 1 ? max(w * 0.22, min(w * 1.08, (maxWidth - w) / CGFloat(n - 1))) : 0
        ZStack(alignment: .topLeading) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { k, card in
                BlackjackCardView(card: card, width: w)
                    .frame(width: w, height: h)
                    .offset(x: CGFloat(k) * step)
                    .transition(.identity)
            }
        }
        .frame(width: n == 0 ? w : w + step * CGFloat(n - 1), height: h, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// Carta de la baraja francesa en píxeles.
struct BlackjackCardView: View {
    let card: BlackjackCard
    let width: CGFloat

    var body: some View {
        let ink = card.isRed ? Color(hex: 0xD8002A) : Color.black
        ZStack {
            Rectangle().fill(.white)
            VStack(alignment: .leading, spacing: 0) {
                Text(card.rankText)
                    .font(Arcade.font(max(10, width * 0.34)))
                    .minimumScaleFactor(0.5)
                BlackjackSuit(suit: card.suit).frame(width: width * 0.26, height: width * 0.26)
            }
            .foregroundStyle(ink)
            .padding(.leading, width * 0.08)
            .padding(.top, width * 0.05)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            BlackjackSuit(suit: card.suit)
                .frame(width: width * 0.5, height: width * 0.5)
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, width * 0.08)
                .padding(.bottom, width * 0.08)
        }
        .overlay(Rectangle().strokeBorder(Color.black, lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(card.rankText) de \(card.suitName)")
    }
}

/// Palo en píxeles: 0 picas, 1 corazones, 2 diamantes, 3 tréboles.
struct BlackjackSuit: Shape {
    let suit: Int

    private static let sprites = [
        ["...#...", "..###..", ".#####.", "#######", "#######", "...#...", "..###.."],
        [".##.##.", "#######", "#######", "#######", ".#####.", "..###..", "...#..."],
        ["...#...", "..###..", ".#####.", "#######", ".#####.", "..###..", "...#..."],
        ["..###..", "..###..", "##.#.##", "#######", "##.#.##", "...#...", "..###.."],
    ]

    func path(in rect: CGRect) -> Path {
        let px = min(rect.width, rect.height) / 7
        var path = Path()
        for (y, row) in Self.sprites[suit].enumerated() {
            for (x, c) in row.enumerated() where c == "#" {
                path.addRect(CGRect(x: rect.minX + CGFloat(x) * px, y: rect.minY + CGFloat(y) * px, width: px + 0.2, height: px + 0.2))
            }
        }
        return path
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: BlackjackModule.definition, players: players, store: nil))
}
