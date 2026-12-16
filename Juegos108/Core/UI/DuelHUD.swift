import SwiftUI

/// Marcador estándar para duelos por turnos: los dos jugadores, de quién es el turno
/// y un texto opcional por jugador (puntos, ficha "X"/"O", etc.).
///
/// Es el `secondary` típico de `FoldAwareSplit`.
struct DuelHUD: View {
    let session: GameSession
    /// Índice del jugador con el turno, o `nil` si nadie (animaciones, fin de ronda).
    var activeIndex: Int?
    /// Texto grande debajo del nombre de cada jugador (por ejemplo el puntaje).
    var detail: (Int) -> String = { _ in "" }
    /// Texto pequeño (por ejemplo "Lanza 2 de 3").
    var caption: (Int) -> String = { _ in "" }
    /// Mensaje central opcional ("Turno de Matt", "¡Bust!").
    var message: String? = nil

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 12) {
                players
                messageView
            }
            players
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Lado a lado; en columnas angostas (iPhone Duo cerrado), una tarjeta sobre otra.
    private var players: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 10) { cards }
                .frame(idealWidth: 270, maxWidth: 520)
            VStack(spacing: 10) { cards }
        }
    }

    private var cards: some View {
        ForEach(session.players.indices, id: \.self) { i in
            PlayerCard(
                player: session.players[i],
                isActive: activeIndex == i,
                seriesWins: session.seriesWins[i],
                detail: detail(i),
                caption: caption(i)
            )
        }
    }

    @ViewBuilder private var messageView: some View {
        if let message, !message.isEmpty {
            Text(message)
                .font(Arcade.font(17))
                .lineSpacing(4)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: message)
        }
    }
}

struct PlayerCard: View {
    let player: Player
    let isActive: Bool
    var seriesWins: Int = 0
    var detail: String = ""
    var caption: String = ""

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                PlayerAvatar(player: player, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.name)
                        .font(Arcade.font(17))
                        .foregroundStyle(player.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(isActive ? "▶ Turno" : "Ganó \(seriesWins)")
                        .font(Arcade.font(10))
                        .foregroundStyle(isActive ? .white : Arcade.gray)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            if !detail.isEmpty {
                Text(detail)
                    .font(Arcade.font(30))
                    .foregroundStyle(isActive ? .white : player.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            if !caption.isEmpty {
                Text(caption)
                    .font(Arcade.font(10))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .arcadeFrame(isActive ? player.color : Arcade.darkGray, lineWidth: isActive ? 4 : 3)
        .accessibilityElement(children: .combine)
        .accessibilityValue("Ganó \(seriesWins) en la serie")
    }
}
