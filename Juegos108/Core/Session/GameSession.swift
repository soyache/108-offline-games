import Foundation
import Observation

/// Resultado de una ronda.
enum GameOutcome: Equatable {
    /// Ganó el jugador en `players[index]`.
    case win(Int)
    case draw
    /// Juego de un jugador terminado con una puntuación.
    case solo(score: Int, isRecord: Bool)
}

/// La partida en curso: quién juega, el marcador de la serie y cómo reportar el resultado.
///
/// Los juegos reciben esta clase y solo necesitan:
/// - `players` para nombres/colores/bots,
/// - `startingPlayerIndex` para saber quién empieza esta ronda,
/// - `finish(winner:)`, `finishDraw()` o `finishSolo(score:)` al terminar.
///
/// Revancha, marcador de la serie, estadísticas e historial los maneja la app.
@MainActor
@Observable
final class GameSession: Identifiable {
    let id = UUID()
    let definition: GameDefinition
    let players: [Player]

    /// Ronda actual (0, 1, 2…). Cambia con cada revancha y fuerza a recrear la vista del juego.
    private(set) var round = 0
    /// Rondas ganadas por cada jugador en esta sesión.
    private(set) var seriesWins: [Int]
    private(set) var seriesDraws = 0
    /// `nil` mientras se juega.
    private(set) var outcome: GameOutcome?

    private let store: ProfileStore?

    init(definition: GameDefinition, players: [Player], store: ProfileStore?) {
        self.definition = definition
        self.players = players
        self.store = store
        self.seriesWins = Array(repeating: 0, count: players.count)
    }

    var isPlaying: Bool { outcome == nil }

    /// `true` mientras la app muestra algo encima del juego (por ejemplo "¿Salir de la partida?").
    /// Los juegos en tiempo real deben detenerse: usen `isRunning` en su `TimelineView`.
    var isPaused = false

    /// Jugando y sin pausa: lo que deben mirar los juegos en tiempo real.
    var isRunning: Bool { isPlaying && !isPaused }

    /// Alterna quién empieza en cada revancha.
    var startingPlayerIndex: Int { players.isEmpty ? 0 : round % players.count }

    /// `true` si hay al menos un bot.
    var hasBot: Bool { players.contains(where: \.isBot) }

    /// Termina la ronda con un ganador (índice en `players`).
    func finish(winner index: Int, scores: [Int]? = nil) {
        guard outcome == nil, players.indices.contains(index) else { return }
        seriesWins[index] += 1
        store?.recordMatch(gameID: definition.id, players: players, winnerIndex: index, scores: scores)
        outcome = .win(index)
        Haptics.success()
    }

    func finishDraw(scores: [Int]? = nil) {
        guard outcome == nil else { return }
        seriesDraws += 1
        store?.recordMatch(gameID: definition.id, players: players, winnerIndex: nil, scores: scores)
        outcome = .draw
        Haptics.selection()
    }

    /// Para juegos de un jugador.
    func finishSolo(score: Int, higherIsBetter: Bool = true) {
        guard outcome == nil, let player = players.first else { return }
        let isRecord = store?.recordSolo(gameID: definition.id, player: player, score: score, higherIsBetter: higherIsBetter) ?? false
        outcome = .solo(score: score, isRecord: isRecord)
        Haptics.success()
    }

    func rematch() {
        outcome = nil
        isPaused = false
        round += 1
    }
}
