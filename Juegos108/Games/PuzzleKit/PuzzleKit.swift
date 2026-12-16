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
        case .easy: Arcade.green
        case .medium: Arcade.orange
        case .hard: Arcade.red
        }
    }
}

/// Récord del jugador activo en un juego (nil si es invitado o aún no tiene).
@MainActor
func puzzleBestScore(store: ProfileStore?, session: GameSession, level: PuzzleLevel? = nil) -> Int? {
    guard let store, let id = session.players.first?.participant.profileID else { return nil }
    return store.profile(id)?.stats(for: session.definition.id).best(level: level?.rawValue)
}

/// "1:05"
func puzzleClock(_ seconds: Int) -> String {
    String(format: "%d:%02d", seconds / 60, seconds % 60)
}

/// Marcador de los puzzles: jugador, estadísticas en "chips" y botones de acción.
struct PuzzleHUD: View {
    let session: GameSession
    let stats: [(label: String, value: String)]
    let message: String?
    let level: PuzzleLevel?
    /// Con el iPhone Duo plegado van en la barra lateral.
    let actions: [AccionBarra]
    @Environment(ProfileStore.self) private var store: ProfileStore?
    @Environment(\.barraLateral) private var barraLateral

    init(
        session: GameSession,
        stats: [(label: String, value: String)],
        message: String? = nil,
        level: PuzzleLevel? = nil,
        actions: [AccionBarra] = []
    ) {
        self.session = session
        self.stats = stats
        self.message = message
        self.level = level
        self.actions = actions
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content(compact: false)
                .fixedSize(horizontal: false, vertical: true)
            content(compact: true)
        }
        .dejaEspacioSalir()
        .padding(.horizontal, 12)
        .barraDuo(actions)
    }

    private var actionButtons: some View {
        ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
            PuzzleActionButton(action: action)
        }
    }

    private func content(compact: Bool) -> some View {
        VStack(spacing: compact ? 8 : 14) {
            HStack(spacing: 10) {
                if let player = session.players.first {
                    PlayerAvatar(player: player, size: compact ? 30 : 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(player.name)
                            .font(Arcade.font(17))
                            .foregroundStyle(player.color)
                            .lineLimit(1)
                        Text(session.definition.title)
                            .font(Arcade.font(13))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer(minLength: 4)
                if let best = puzzleBestScore(store: store, session: session, level: level) {
                    ArcadeLabel("\(best)", systemImage: "crown.fill")
                        .font(Arcade.font(13))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .arcadeFrame(Theme.accent)
                        .accessibilityLabel("Récord \(best)")
                }
            }
            // En columnas angostas (iPhone Duo cerrado) los datos y botones van uno por renglón.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { statBoxes(compact: compact) }
                    .frame(idealWidth: 260, maxWidth: .infinity)
                VStack(spacing: 6) { statRows }
            }
            if let message, !compact {
                Text(message)
                    .font(Arcade.font(13))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
            if !barraLateral, !actions.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { actionButtons }
                        .frame(idealWidth: 260, maxWidth: .infinity)
                    VStack(spacing: 8) { actionButtons }
                }
            }
        }
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
    }

    private func statBoxes(compact: Bool) -> some View {
        ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
            VStack(spacing: 2) {
                Text(stat.label)
                    .font(Arcade.font(compact ? 10 : 13))
                    .foregroundStyle(Theme.secondaryText)
                Text(stat.value)
                    .font(Theme.titleFont(compact ? 20 : 27))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 6 : 10)
            .cardStyle(cornerRadius: 14)
        }
    }

    private var statRows: some View {
        ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
            HStack {
                Text(stat.label).foregroundStyle(Theme.secondaryText)
                Spacer(minLength: 4)
                Text(stat.value).foregroundStyle(.white)
            }
            .font(Arcade.font(13))
            .lineLimit(1)
        }
    }
}

/// Botón pequeño redondeado para las acciones del HUD (Deshacer, Bandera, Terminar…).
struct PuzzleActionButton: View {
    let action: AccionBarra

    var body: some View {
        Button {
            Haptics.tap()
            Sonido.play(.toque)
            action.accion()
        } label: {
            ArcadeLabel(action.titulo, systemImage: action.simbolo)
                .font(Arcade.font(13))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(action.encendido ? .black : action.color)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .arcadeFrame(action.color, fill: action.encendido ? action.color : .black)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!action.habilitado)
        .opacity(action.habilitado ? 1 : 0.4)
    }
}

/// Pantalla de inicio de un puzzle: elegir dificultad. Se recuerda la última elección.
struct PuzzleLevelPicker: View {
    let definition: GameDefinition
    var details: (PuzzleLevel) -> String
    let onPick: (PuzzleLevel) -> Void

    var body: some View {
        VStack(spacing: 18) {
            GameIcon(definition: definition)
                .frame(width: 96, height: 96)
            ArcadeTitle(definition.title, size: 40)
            Text("Elige la dificultad")
                .font(Arcade.font(17))
                .foregroundStyle(Theme.secondaryText)
            VStack(spacing: 10) {
                ForEach(PuzzleLevel.allCases) { level in
                    Button {
                        Haptics.tap()
                        Sonido.play(.empezar)
                        onPick(level)
                    } label: {
                        HStack(spacing: 14) {
                            ArcadeSymbol(systemName: level.symbol)
                                .font(Arcade.font(20))
                                .foregroundStyle(level.tint)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(level.title)
                                    .font(Arcade.font(17))
                                    .foregroundStyle(.white)
                                Text(details(level))
                                    .font(Arcade.font(13))
                                    .foregroundStyle(Theme.secondaryText)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            ArcadeSymbol(systemName: "chevron.right")
                                .font(Arcade.font(10))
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
        #if DEBUG
        .onAppear {
            if let level = DebugLaunch.level.flatMap(PuzzleLevel.init(rawValue:)) { onPick(level) }
        }
        #endif
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Banner breve en el centro del tablero ("¡Ganaste!", "¡Boom!").
struct PuzzleBanner: View {
    let text: String
    var symbol: String = "sparkles"
    var tint: Color = Theme.accent

    var body: some View {
        ArcadeLabel(text, systemImage: symbol)
            .font(Theme.titleFont(26))
            .foregroundStyle(tint)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .arcadeFrame(tint, lineWidth: 4)
            .transition(.identity)
    }
}
