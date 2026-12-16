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
            VStack(spacing: 16) {
                players(roomy: true)
                messageView(size: 20)
            }
            VStack(spacing: 12) {
                players(roomy: false)
                messageView(size: 17)
            }
            players(roomy: false)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Lado a lado; en columnas angostas (iPhone Duo cerrado), una tarjeta sobre otra.
    /// `roomy`: si sobra ancho (Duo abierto), tarjetas grandes que se leen desde el otro lado de la mesa.
    private func players(roomy: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            if roomy {
                HStack(alignment: .top, spacing: 14) { cards(roomy: true) }
                    .frame(idealWidth: 500, maxWidth: 640)
            }
            HStack(alignment: .top, spacing: 10) { cards(roomy: false) }
                .frame(idealWidth: 270, maxWidth: 520)
            VStack(spacing: 10) { cards(roomy: false) }
        }
    }

    private func cards(roomy: Bool) -> some View {
        ForEach(session.players.indices, id: \.self) { i in
            PlayerCard(
                player: session.players[i],
                isActive: activeIndex == i,
                seriesWins: session.seriesWins[i],
                detail: detail(i),
                caption: caption(i),
                roomy: roomy
            )
        }
    }

    @ViewBuilder private func messageView(size: CGFloat) -> some View {
        if let message, !message.isEmpty {
            Text(message)
                .font(Arcade.font(size))
                .lineSpacing(4)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PlayerCard: View {
    let player: Player
    let isActive: Bool
    var seriesWins: Int = 0
    var detail: String = ""
    var caption: String = ""
    var roomy = false

    var body: some View {
        VStack(spacing: roomy ? 10 : 7) {
            HStack(spacing: roomy ? 12 : 8) {
                PlayerAvatar(player: player, size: roomy ? 54 : 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.name)
                        .font(Arcade.font(roomy ? 27 : 17))
                        .foregroundStyle(player.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(isActive ? "▶ Turno" : "Ganó \(seriesWins)")
                        .font(Arcade.font(roomy ? 17 : 13))
                        .foregroundStyle(isActive ? .white : Arcade.gray)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            if !detail.isEmpty {
                Text(detail)
                    .font(Arcade.font(roomy ? 50 : 33))
                    .foregroundStyle(isActive ? .white : player.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            if !caption.isEmpty {
                Text(caption)
                    .font(Arcade.font(roomy ? 17 : 13))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        // Sin esto, un punto de menos en la altura encoge el nombre.
        .fixedSize(horizontal: false, vertical: true)
        .padding(roomy ? 14 : 10)
        .frame(maxWidth: .infinity)
        .arcadeFrame(isActive ? player.color : Arcade.darkGray, lineWidth: isActive ? 4 : 3)
        .accessibilityElement(children: .combine)
        .accessibilityValue("Ganó \(seriesWins) en la serie")
    }
}
