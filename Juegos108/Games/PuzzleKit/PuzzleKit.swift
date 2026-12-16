import SwiftUI

// Piezas compartidas por los puzzles de un jugador (2048, Buscaminas, Sudoku, Solitario, Memoria).
// Todo lleva el prefijo `Puzzle` para no chocar con otros juegos.

/// Dificultad que elige el jugador dentro de un puzzle (no es la del bot).
enum PuzzleLevel: String, CaseIterable, Identifiable {
    case easy, medium, hard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Medio"
        case .hard: "Difícil"
        }
    }

    var symbol: String {
        switch self {
        case .easy: "leaf.fill"
        case .medium: "flame.fill"
        case .hard: "bolt.fill"
        }
    }

    var tint: Color {
        switch self {
        case .easy: Color(hex: 0x3DDC97)
        case .medium: Color(hex: 0xFF9F43)
        case .hard: Color(hex: 0xFF5D73)
        }
    }
}

/// Récord del jugador activo en un juego (nil si es invitado o aún no tiene).
@MainActor
func puzzleBestScore(store: ProfileStore?, session: GameSession) -> Int? {
    guard let store, let id = session.players.first?.participant.profileID else { return nil }
    return store.profile(id)?.stats(for: session.definition.id).bestScore
}

/// "1:05"
func puzzleClock(_ seconds: Int) -> String {
    String(format: "%d:%02d", seconds / 60, seconds % 60)
}

/// Marcador de los puzzles: jugador, estadísticas en "chips" y botones de acción.
struct PuzzleHUD<Actions: View>: View {
    let session: GameSession
    let stats: [(label: String, value: String)]
    let message: String?
    let actions: Actions
    @Environment(ProfileStore.self) private var store: ProfileStore?

    init(
        session: GameSession,
        stats: [(label: String, value: String)],
        message: String? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.session = session
        self.stats = stats
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content(compact: false)
            content(compact: true)
        }
        .padding(.top, 44)
        .padding(.horizontal, 12)
    }

    private func content(compact: Bool) -> some View {
        VStack(spacing: compact ? 8 : 14) {
            HStack(spacing: 10) {
                if let player = session.players.first {
                    PlayerAvatar(player: player, size: compact ? 30 : 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(player.name)
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(player.color)
                            .lineLimit(1)
                        Text(session.definition.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer(minLength: 4)
                if let best = puzzleBestScore(store: store, session: session) {
                    Label("\(best)", systemImage: "crown.fill")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.accent.opacity(0.14), in: Capsule())
                        .accessibilityLabel("Récord \(best)")
                }
            }
            HStack(spacing: 8) {
                ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                    VStack(spacing: 2) {
                        Text(stat.label.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.secondaryText)
                        Text(stat.value)
                            .font(Theme.titleFont(compact ? 18 : 22))
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, compact ? 6 : 10)
                    .cardStyle(cornerRadius: 14)
                }
            }
            if let message, !compact {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
            HStack(spacing: 8) { actions }
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }
}

/// Botón pequeño redondeado para las acciones del HUD (Deshacer, Bandera, Terminar…).
struct PuzzleActionButton: View {
    let title: String
    let symbol: String
    var isOn = false
    var tint: Color = .white
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label(title, systemImage: symbol)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isOn ? .black : tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity)
                .background(isOn ? AnyShapeStyle(tint) : AnyShapeStyle(Color.white.opacity(0.12)), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }
}

/// Pantalla de inicio de un puzzle: elegir dificultad. Se recuerda la última elección.
struct PuzzleLevelPicker: View {
    let definition: GameDefinition
    var details: (PuzzleLevel) -> String
    let onPick: (PuzzleLevel) -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: definition.symbol)
                .font(.system(size: 54, weight: .bold))
                .foregroundStyle(
                    LinearGradient(colors: definition.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .shadow(color: (definition.colors.first ?? .clear).opacity(0.6), radius: 16)
            Text(definition.title)
                .font(Theme.titleFont(34))
                .foregroundStyle(.white)
            Text("Elige la dificultad")
                .font(.headline)
                .foregroundStyle(Theme.secondaryText)
            VStack(spacing: 10) {
                ForEach(PuzzleLevel.allCases) { level in
                    Button {
                        Haptics.tap()
                        onPick(level)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: level.symbol)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(level.tint)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(level.title)
                                    .font(.system(.headline, design: .rounded).weight(.heavy))
                                    .foregroundStyle(.white)
                                Text(details(level))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.secondaryText)
                        }
                        .padding(14)
                        .cardStyle(cornerRadius: 18)
                    }
                    .buttonStyle(CardPressStyle())
                }
            }
            .frame(maxWidth: 360)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Banner breve en el centro del tablero ("¡Ganaste!", "¡Boom!").
struct PuzzleBanner: View {
    let text: String
    var symbol: String = "sparkles"
    var tint: Color = Theme.accent

    var body: some View {
        Label(text, systemImage: symbol)
            .font(Theme.titleFont(26))
            .foregroundStyle(tint)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.5), lineWidth: 1.5))
            .shadow(color: tint.opacity(0.5), radius: 18)
            .transition(.scale(scale: 0.7).combined(with: .opacity))
    }
}
