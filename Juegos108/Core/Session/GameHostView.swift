import SwiftUI

/// Pantalla completa que aloja cualquier juego: fondo, botón de salir, resultado y revancha.
struct GameHostView: View {
    let session: GameSession
    @Environment(\.dismiss) private var dismiss
    @State private var confirmExit = false

    var body: some View {
        ZStack {
            AppBackground()

            session.definition.makeView(session)
                .id(session.round)
                .transition(.opacity)

            if let outcome = session.outcome {
                ResultOverlay(session: session, outcome: outcome, onRematch: {
                    withAnimation(.spring(duration: 0.4)) { session.rematch() }
                }, onExit: { dismiss() })
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .zIndex(10)
            }
        }
        .overlay {
            if session.isPlaying {
                GeometryReader { proxy in
                    closeButton
                        .position(closeButtonPosition(in: proxy.size))
                }
            }
        }
        .onChange(of: confirmExit) { _, showing in
            session.isPaused = showing
        }
        .animation(.spring(duration: 0.4), value: session.outcome)
        // Alerta y no confirmationDialog: con el Duo abierto (ancho regular) el diálogo se vuelve un
        // popover sin el botón "Seguir jugando" y anclado lejos de la X.
        .alert("¿Salir de la partida?", isPresented: $confirmExit) {
            Button("Salir", role: .destructive) { dismiss() }
            Button("Seguir jugando", role: .cancel) {}
        } message: {
            Text("La ronda actual no se guardará.")
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private var closeButton: some View {
        Button {
            confirmExit = true
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 36, height: 36)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel("Salir de la partida")
    }

    private func closeButtonPosition(in size: CGSize) -> CGPoint {
        switch session.definition.closeButton {
        case .topLeading:
            return CGPoint(x: 12 + 18, y: 6 + 18)
        case .midline:
            // La red/línea central: horizontal si la cancha es alta, vertical si es ancha.
            return size.height >= size.width
                ? CGPoint(x: 6 + 18, y: size.height / 2)
                : CGPoint(x: size.width / 2, y: 6 + 18)
        }
    }
}

/// Tarjeta de fin de ronda.
struct ResultOverlay: View {
    let session: GameSession
    let outcome: GameOutcome
    var onRematch: () -> Void
    var onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()

            VStack(spacing: 20) {
                header
                if session.players.count > 1 {
                    SeriesScoreView(session: session)
                }
                VStack(spacing: 10) {
                    Button(session.players.count > 1 ? "Revancha" : "Jugar otra vez", action: onRematch)
                        .buttonStyle(PrimaryButtonStyle())
                    Button("Salir", action: onExit)
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(24)
            .frame(maxWidth: 380)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.15)))
            .padding(24)
        }
    }

    @ViewBuilder private var header: some View {
        switch outcome {
        case .win(let index):
            let player = session.players[index]
            VStack(spacing: 12) {
                PlayerAvatar(player: player, size: 84)
                Text(player.isBot ? "Gana \(player.name)" : "¡Gana \(player.name)!")
                    .font(Theme.titleFont(30))
                    .foregroundStyle(player.color)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Text(session.definition.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
            }
        case .draw:
            VStack(spacing: 12) {
                Image(systemName: "equal.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.white.opacity(0.9))
                Text("¡Empate!")
                    .font(Theme.titleFont(32))
                    .foregroundStyle(.white)
            }
        case .solo(let score, let isRecord):
            VStack(spacing: 10) {
                if isRecord {
                    Label("¡Nuevo récord!", systemImage: "crown.fill")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Theme.accent)
                }
                Text("\(score)")
                    .font(Theme.titleFont(64))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                Text("puntos")
                    .font(.headline)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

/// "Matt 2 – 1 Pedro"
struct SeriesScoreView: View {
    let session: GameSession

    var body: some View {
        HStack(spacing: 14) {
            if session.players.count == 2 {
                side(0)
                VStack(spacing: 2) {
                    Text("\(session.seriesWins[0]) – \(session.seriesWins[1])")
                        .font(Theme.titleFont(30))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    if session.seriesDraws > 0 {
                        Text("\(session.seriesDraws) empate\(session.seriesDraws == 1 ? "" : "s")")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                side(1)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .cardStyle(cornerRadius: 18)
    }

    private func side(_ i: Int) -> some View {
        let p = session.players[i]
        return VStack(spacing: 4) {
            PlayerAvatar(player: p, size: 34)
            Text(p.name)
                .font(.caption.weight(.bold))
                .foregroundStyle(p.color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}
