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
        Sonido.play(.ficha, notas: player * 5)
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
                Sonido.play(.cuenta, notas: step * 3)
                guard await session.wait(.milliseconds(420)) else { return }
            }
            let w = match.play(a, b)
            withAnimation(.linear(duration: 0.14)) { phase = .reveal(winner: w) }
            if let w {
                Haptics.thud()
                let hand = w == 0 ? a : b
                // Cada mano gana con su propio golpe: aplasta, envuelve o corta.
                Sonido.play(hand == .rock ? .explosion : hand == .paper ? .voltear : .captura)
                Sonido.play(.par)
                Impacto.golpe(hand == .rock ? .fuerte : .medio, color: session.players[w].color)
            } else {
                Haptics.selection()
                Sonido.play(.pared)
            }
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
        FaceOffLayout(sceneFraction: 0.3, entreDosPersonas: session.esEntreDosPersonas) { i in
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
                .font(Arcade.font(13))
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

    /// Uno al lado del otro; en paneles altos (Duo cerrado), uno sobre otro.
    private var buttons: some View {
        GeometryReader { proxy in
            let tall = proxy.size.height > proxy.size.width
            let outer = tall ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            let inner = tall ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 6))
            outer {
                ForEach(RPSHand.allCases, id: \.self) { hand in
                    Button {
                        game.pick(hand, for: player)
                    } label: {
                        inner {
                            PixelSprite(rows: hand.sprite).frame(maxWidth: 96, maxHeight: 96)
                            Text(hand.title)
                                .font(Arcade.font(tall ? 17 : 13))
                                .foregroundStyle(.white)
                                .fixedSize()
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: tall ? .infinity : 150)
                        .arcadeFrame(.white)
                    }
                    .buttonStyle(CardPressStyle())
                    .accessibilityLabel(hand.title)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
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
            fists(handSize: handSize, wide: wide, raised: false) {
                Text("VS")
                    .font(Theme.titleFont(40))
                    .foregroundStyle(Theme.accent)
            }
        case .countdown(let step):
            // Las jugadas suben y bajan con cada palabra, como las manos en la vida real.
            fists(handSize: handSize, wide: wide, raised: step % 2 == 0) {
                Text(["Piedra…", "Papel…", "¡Tijera!"][step])
                    .font(Theme.titleFont(27))
                    .foregroundStyle(.white)
                    .fixedSize()
            }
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

    /// Las dos jugadas tapadas con un letrero en medio.
    private func fists<Label: View>(handSize: CGFloat, wide: Bool, raised: Bool, @ViewBuilder label: () -> Label) -> some View {
        let layout = wide ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 14))
        let lift = raised ? -handSize * 0.12 : 0
        return layout {
            hidden(0, size: handSize * 0.8).offset(y: lift)
            label().frame(width: 130)
            hidden(1, size: handSize * 0.8).offset(y: lift)
        }
        .accessibilityHidden(true)
    }

    /// Recuadro con "?"; se llena del color del jugador cuando ya eligió.
    private func hidden(_ i: Int, size: CGFloat) -> some View {
        let ready = game.picks[i] != nil
        let color = game.session.players[i].color
        return Text("?")
            .font(Arcade.font(max(27, min(50, size * 0.5))))
            .foregroundStyle(ready ? .black : color)
            .frame(width: size, height: size)
            .background(ready ? color : .black)
            .arcadeFrame(color, lineWidth: 4)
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
            .background {
                if won {
                    EstallidoView(color: color, cantidad: 40, alcance: size * 0.9)
                        .frame(width: size * 3, height: size * 3)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityLabel("\(game.session.players[player].name): \(h.title)")
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: RPSModule.definition, players: players, store: nil))
}
