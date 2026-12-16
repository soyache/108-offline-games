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
    private(set) var isPaused = false

    /// `true` cuando la persona salió de la partida: ya nada se guarda.
    private(set) var isAbandoned = false

    @ObservationIgnored private var pauseStart: Date?
    @ObservationIgnored private var pauses: [(start: Date, end: Date)] = []

    func setPaused(_ paused: Bool, at now: Date = .now) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused {
            pauseStart = now
        } else if let start = pauseStart {
            pauses.append((start, now))
            pauseStart = nil
        }
    }

    /// Salir a mitad de la ronda: detiene a los bots y descarta cualquier resultado pendiente.
    func abandon() { isAbandoned = true }

    /// Segundos jugados entre dos momentos, sin contar las pausas. Para los relojes de los juegos.
    func activeTime(from start: Date, to end: Date) -> TimeInterval {
        var paused = pauses
        if let pauseStart { paused.append((pauseStart, .distantFuture)) }
        let stopped = paused.reduce(0.0) { total, pause in
            total + max(0, min(pause.end, end).timeIntervalSince(max(pause.start, start)))
        }
        return max(0, end.timeIntervalSince(start) - stopped)
    }

    /// Espera de un juego ("el bot piensa", "se ve la jugada final"). El tiempo se detiene en pausa.
    /// Devuelve `false` si la ronda ya no existe (salieron o hubo revancha): hay que parar ahí.
    ///
    /// ```swift
    /// guard await session.wait(.milliseconds(600)) else { return }
    /// ```
    func wait(_ duration: Duration) async -> Bool {
        let clock = ContinuousClock()
        let slice = Duration.milliseconds(50)
        let startRound = round
        var remaining = duration
        while !isAbandoned, round == startRound, !Task.isCancelled {
            if isPaused {
                try? await Task.sleep(for: slice)
                continue
            }
            guard remaining > .zero else { return true }
            let before = clock.now
            try? await Task.sleep(for: min(remaining, slice))
            remaining -= clock.now - before
        }
        return false
    }

    /// Jugando y sin pausa: lo que deben mirar los juegos en tiempo real.
    var isRunning: Bool { isPlaying && !isPaused }

    /// Alterna quién empieza en cada revancha.
    var startingPlayerIndex: Int { players.isEmpty ? 0 : round % players.count }

    /// `true` si hay al menos un bot.
    var hasBot: Bool { players.contains(where: \.isBot) }

    /// Dos personas con el mismo teléfono, una enfrente de la otra.
    var esEntreDosPersonas: Bool { players.count == 2 && !hasBot }

    /// Hacia quién mira la pantalla en los juegos que se voltean por turnos (ver `giraHacia`).
    private(set) var ladoActivo = 0
    func mirar(a jugador: Int) { if ladoActivo != jugador { ladoActivo = jugador } }

    /// Termina la ronda con un ganador (índice en `players`).
    func finish(winner index: Int, scores: [Int]? = nil) {
        guard outcome == nil, !isAbandoned, players.indices.contains(index) else { return }
        seriesWins[index] += 1
        store?.recordMatch(gameID: definition.id, players: players, winnerIndex: index, scores: scores)
        outcome = .win(index)
        Sonido.play(players[index].isBot ? .derrota : .victoria)
        Haptics.success()
    }

    func finishDraw(scores: [Int]? = nil) {
        guard outcome == nil, !isAbandoned else { return }
        seriesDraws += 1
        store?.recordMatch(gameID: definition.id, players: players, winnerIndex: nil, scores: scores)
        outcome = .draw
        Sonido.play(.empate)
        Haptics.selection()
    }

    /// Para juegos de un jugador. `level`: dificultad, si el juego lleva un récord por cada una.
    func finishSolo(score: Int, higherIsBetter: Bool = true, level: String? = nil) {
        guard outcome == nil, !isAbandoned, let player = players.first else { return }
        let isRecord = store?.recordSolo(gameID: definition.id, player: player, score: score, higherIsBetter: higherIsBetter, level: level) ?? false
        outcome = .solo(score: score, isRecord: isRecord)
        Sonido.play(isRecord ? .record : .finSolo)
        Haptics.success()
    }

    func rematch() {
        outcome = nil
        setPaused(false)
        pauses.removeAll()
        round += 1
    }
}
