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

    private var players: some View {
        HStack(alignment: .top, spacing: 10) {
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
        .frame(maxWidth: 520)
    }

    @ViewBuilder private var messageView: some View {
        if let message, !message.isEmpty {
            Text(message)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(.white.opacity(0.9))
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
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                PlayerAvatar(player: player, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(player.name)
                        .font(.system(.subheadline, design: .rounded).weight(.heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("Serie: \(seriesWins)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 0)
            }
            if !detail.isEmpty {
                Text(detail)
                    .font(Theme.titleFont(30))
                    .foregroundStyle(player.color)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            if !caption.isEmpty {
                Text(caption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isActive ? player.color.opacity(0.22) : Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isActive ? player.color : .white.opacity(0.1), lineWidth: isActive ? 2 : 1)
        )
        .shadow(color: isActive ? player.color.opacity(0.4) : .clear, radius: 10)
        .scaleEffect(isActive ? 1.0 : 0.96)
        .animation(.spring(duration: 0.3), value: isActive)
    }
}
