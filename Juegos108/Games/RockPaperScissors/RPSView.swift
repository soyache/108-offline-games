import SwiftUI

/// Estado de una partida de Piedra, papel o tijera.
@MainActor
@Observable
final class RPSGame {
    enum Phase: Equatable {
        /// Los dos eligen en secreto.
        case choosing
        /// "Piedra… papel… tijera…" (paso 0, 1, 2).
        case countdown(Int)
        /// Manos a la vista. `winner` nil = empate.
        case reveal(winner: Int?)
        case over
    }

    let session: GameSession
    private(set) var match = RPSMatch()
    private(set) var picks: [RPSHand?] = [nil, nil]
    private(set) var phase: Phase = .choosing
    @ObservationIgnored private var rng = SystemRandomNumberGenerator()

    init(session: GameSession) {
        self.session = session
    }

    func start() { botPicks() }

    func pick(_ hand: RPSHand, for player: Int) {
        guard phase == .choosing, picks[player] == nil, session.players[player].isHuman else { return }
        picks[player] = hand
        Haptics.tap()
        checkBothReady()
    }

    private func botPicks() {
        for i in 0..<2 {
            guard let d = session.players[i].botDifficulty else { continue }
            let hand = RPSAI.choose(
                difficulty: d,
                opponentHistory: match.hands(of: 1 - i),
                myHistory: match.hands(of: i),
                using: &rng
            )
            Task {
                guard await session.wait(.milliseconds(Int.random(in: 500...1100))) else { return }
                guard phase == .choosing, picks[i] == nil else { return }
                picks[i] = hand
                checkBothReady()
            }
        }
    }

    private func checkBothReady() {
        guard let a = picks[0], let b = picks[1] else { return }
        Task {
            for step in 0..<3 {
                withAnimation(.linear(duration: 0.14)) { phase = .countdown(step) }
                Haptics.selection()
                guard await session.wait(.milliseconds(420)) else { return }
            }
            let w = match.play(a, b)
            withAnimation(.linear(duration: 0.14)) { phase = .reveal(winner: w) }
            if w == nil { Haptics.selection() } else { Haptics.thud() }
            guard await session.wait(.milliseconds(1700)) else { return }
            if let final = match.winner {
                phase = .over
                session.finish(winner: final, scores: match.wins)
            } else {
                withAnimation(.linear(duration: 0.14)) {
                    picks = [nil, nil]
                    phase = .choosing
                }
                botPicks()
            }
        }
    }

    var lastRound: [RPSHand]? { match.rounds.last }
}

struct RPSView: View {
    let session: GameSession
    @State private var game: RPSGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: RPSGame(session: session))
    }

    var body: some View {
        FaceOffLayout(sceneFraction: 0.3) { i in
            RPSPanel(game: game, player: i)
        } scene: {
            RPSScene(game: game)
        }
        .onAppear { game.start() }
    }
}

/// Controles y marcador de un jugador.
private struct RPSPanel: View {
    let game: RPSGame
    let player: Int

    private var me: Player { game.session.players[player] }

    var body: some View {
        VStack(spacing: 12) {
            header

            Group {
                if game.phase == .choosing {
                    if me.isBot {
                        status(game.picks[player] == nil ? "Pensando…" : "¡Listo!", symbol: game.picks[player] == nil ? "cpu" : "checkmark.circle.fill")
                    } else if game.picks[player] != nil {
                        status("¡Listo! Esperando al rival", symbol: "checkmark.circle.fill")
                    } else {
                        buttons
                    }
                } else {
                    status(phaseText, symbol: "eye.fill")
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(14)
        .frame(maxWidth: 520, maxHeight: .infinity)
        .arcadeFrame(game.phase == .choosing && game.picks[player] == nil ? me.color : Arcade.darkGray, lineWidth: 4)
        .frame(maxWidth: .infinity)
    }

    /// En un renglón; en paneles angostos (iPhone Duo cerrado), en dos.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                identity
                Spacer()
                wins
            }
            .frame(idealWidth: 260, maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { identity }
                wins
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var identity: some View {
        PlayerAvatar(player: me, size: 36)
        VStack(alignment: .leading, spacing: 2) {
            Text(me.name)
                .font(Arcade.font(17))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("Serie: \(game.session.seriesWins[player])")
                .font(Arcade.font(10))
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var wins: some View {
        HStack(spacing: 6) {
            ForEach(0..<game.match.target, id: \.self) { k in
                Rectangle()
                    .fill(k < game.match.wins[player] ? me.color : .black)
                    .frame(width: 15, height: 15)
                    .overlay(Rectangle().strokeBorder(.white, lineWidth: 3))
            }
        }
        .animation(.linear(duration: 0.14), value: game.match.wins[player])
    }

    private var buttons: some View {
        HStack(spacing: 6) {
            ForEach(RPSHand.allCases, id: \.self) { hand in
                Button {
                    game.pick(hand, for: player)
                } label: {
                    VStack(spacing: 4) {
                        PixelSprite(rows: hand.sprite).frame(maxWidth: 64, maxHeight: 64)
                        Text(hand.title)
                            .font(Arcade.font(10))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .frame(maxWidth: .infinity, maxHeight: 110)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 6)
                    .arcadeFrame(.white)
                }
                .buttonStyle(CardPressStyle())
                .accessibilityLabel(hand.title)
            }
        }
        .transition(.identity)
    }

    private func status(_ text: String, symbol: String) -> some View {
        ArcadeLabel(text, systemImage: symbol)
            .font(Arcade.font(17))
            .foregroundStyle(.white.opacity(0.85))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var phaseText: String {
        switch game.phase {
        case .reveal(let w?): w == player ? "¡Ganaste la ronda!" : "Perdiste la ronda"
        case .reveal(nil): "Empate, otra vez"
        case .over: "Fin de la partida"
        default: "¡Atento!"
        }
    }
}

/// Centro de la mesa: cuenta regresiva y manos reveladas.
private struct RPSScene: View {
    let game: RPSGame

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= proxy.size.height
            let handSize = wide
                ? min(proxy.size.height * 0.7, proxy.size.width * 0.3)
                : min(proxy.size.width * 0.7, proxy.size.height * 0.3)
            ZStack {
                Rectangle()
                    .fill(.black)
                    .padding(6)
                content(handSize: handSize, wide: wide)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var roundWinner: Int? {
        switch game.phase {
        case .reveal(let w): w
        case .over: game.match.winner
        default: nil
        }
    }

    @ViewBuilder
    private func content(handSize: CGFloat, wide: Bool) -> some View {
        switch game.phase {
        case .choosing:
            Text("VS")
                .font(Theme.titleFont(max(24, handSize * 0.6)))
                .foregroundStyle(Theme.accent)
        case .countdown(let step):
            Text(["Piedra…", "Papel…", "¡Tijera!"][step])
                .font(Theme.titleFont(max(22, min(44, handSize * 0.4))))
                .foregroundStyle(.white)
                .id(step)
                .transition(.identity)
        case .reveal, .over:
            if let hands = game.lastRound {
                let layout = wide
                    ? AnyLayout(HStackLayout(spacing: handSize * 0.35))
                    : AnyLayout(VStackLayout(spacing: handSize * 0.2))
                layout {
                    // En vertical (cara a cara) la mano del jugador de arriba va girada hacia él.
                    hand(hands[0], player: 0, size: handSize)
                    hand(hands[1], player: 1, size: handSize)
                        .rotationEffect(.degrees(wide ? 180 : 0))
                }
                .transition(.identity)
            }
        }
    }

    private func hand(_ h: RPSHand, player: Int, size: CGFloat) -> some View {
        let color = game.session.players[player].color
        let won = roundWinner == player
        let lost = roundWinner == 1 - player
        return PixelSprite(rows: h.sprite)
            .padding(size * 0.12)
            .frame(width: size, height: size)
            .arcadeFrame(won ? Arcade.yellow : color, lineWidth: won ? 6 : 3)
            .opacity(lost ? 0.45 : 1)
            .accessibilityLabel("\(game.session.players[player].name): \(h.title)")
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: RPSModule.definition, players: players, store: nil))
}
