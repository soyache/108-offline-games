import Foundation
import Observation

/// Una partida terminada, para el historial y el cara a cara.
struct MatchRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var gameID: String
    var date: Date = .now
    var participants: [Participant]
    /// Nombres en el momento de jugar (por si luego se borra o renombra el perfil).
    var names: [String]
    var colors: [PlayerColor]
    /// `nil` = empate. En juegos de un jugador es 0 si se registró puntuación.
    var winnerIndex: Int?
    var scores: [Int]?
}

/// Guarda perfiles, estadísticas e historial en un JSON local. 100% offline.
@MainActor
@Observable
final class ProfileStore {
    private(set) var profiles: [Profile] = []
    private(set) var history: [MatchRecord] = []
    /// Última selección de jugadores por modo de juego, para no repetir la configuración.
    private(set) var lastParticipants: [String: [Participant]] = [:]

    private let fileURL: URL?
    private static let historyLimit = 1000

    private struct Snapshot: Codable {
        var profiles: [Profile]
        var history: [MatchRecord]
        var lastParticipants: [String: [Participant]]?
        /// Registros que no se pudieron leer (no se guarda).
        var damaged = 0

        private enum CodingKeys: String, CodingKey { case profiles, history, lastParticipants }

        init(profiles: [Profile], history: [MatchRecord], lastParticipants: [String: [Participant]]) {
            self.profiles = profiles
            self.history = history
            self.lastParticipants = lastParticipants
        }

        /// Cada registro se lee por separado: uno dañado no se lleva a los demás.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let readProfiles = try c.decode([Readable<Profile>].self, forKey: .profiles)
            let readHistory = (try? c.decode([Readable<MatchRecord>].self, forKey: .history)) ?? []
            profiles = readProfiles.compactMap(\.value)
            history = readHistory.compactMap(\.value)
            lastParticipants = try? c.decodeIfPresent([String: [Participant]].self, forKey: .lastParticipants)
            damaged = readProfiles.count - profiles.count + readHistory.count - history.count
        }
    }

    private struct Readable<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    /// - Parameter fileURL: `nil` = solo en memoria (previews y tests).
    init(fileURL: URL? = ProfileStore.defaultURL) {
        self.fileURL = fileURL
        load()
    }

    nonisolated static var defaultURL: URL? {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("juegos108-store.json")
    }

    static func preview() -> ProfileStore {
        let store = ProfileStore(fileURL: nil)
        store.addProfile(name: "Matt", color: .azul, emoji: "😎")
        store.addProfile(name: "Pedro", color: .rojo, emoji: "")
        store.addProfile(name: "Ana", color: .morado, emoji: "🦄")
        return store
    }

    // MARK: Perfiles

    func profile(_ id: UUID) -> Profile? { profiles.first { $0.id == id } }

    @discardableResult
    func addProfile(name: String, color: PlayerColor, emoji: String = "") -> Profile {
        let profile = Profile(name: name.trimmingCharacters(in: .whitespacesAndNewlines), color: color, emoji: emoji)
        profiles.append(profile)
        save()
        return profile
    }

    func updateProfile(_ profile: Profile) {
        guard let i = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[i] = profile
        save()
    }

    func deleteProfile(_ id: UUID) {
        profiles.removeAll { $0.id == id }
        for key in lastParticipants.keys {
            lastParticipants[key]?.removeAll { $0.profileID == id }
        }
        save()
    }

    func resetStats(for id: UUID) {
        guard let i = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[i].stats = [:]
        save()
    }

    /// Color libre sugerido para un perfil nuevo.
    func suggestedColor() -> PlayerColor {
        let used = Set(profiles.map(\.color))
        let bots = Set(BotDifficulty.allCases.map(\.playerColor))
        let free = PlayerColor.allCases.filter { !used.contains($0) }
        return free.first { !bots.contains($0) } ?? free.first ?? PlayerColor.allCases.randomElement()!
    }

    // MARK: Participantes

    /// Convierte un `Participant` en `Player` listo para jugar.
    func resolve(_ participant: Participant) -> Player {
        switch participant {
        case .profile(let id):
            if let p = profile(id) {
                return Player(id: id.uuidString, name: p.name, colorChoice: p.color, emoji: p.emoji, participant: participant)
            }
            return Player(id: id.uuidString, name: "Jugador", colorChoice: .blanco, emoji: "", participant: participant)
        case .bot(let difficulty):
            return Player(id: "bot-\(difficulty.rawValue)", name: difficulty.botName, colorChoice: difficulty.playerColor, emoji: "", participant: participant)
        case .guest(let n):
            let colors: [PlayerColor] = [.cian, .rosa, .lima, .naranja]
            return Player(id: "guest-\(n)", name: "Invitado \(n)", colorChoice: colors[(n - 1) % colors.count], emoji: "", participant: participant)
        }
    }

    /// Jugadores de una partida, sin dos del mismo color. Los perfiles conservan el suyo;
    /// cambia el bot o el invitado y, entre dos perfiles iguales, el segundo.
    func resolve(_ participants: [Participant]) -> [Player] {
        var players = participants.map { resolve($0) }
        var used: Set<PlayerColor> = []
        let order = players.indices.filter { players[$0].participant.profileID != nil }
            + players.indices.filter { players[$0].participant.profileID == nil }
        let alternatives: [PlayerColor] = [.cian, .amarillo, .rosa, .verde, .naranja, .azul, .blanco]
        for i in order {
            if used.contains(players[i].colorChoice),
               let free = alternatives.first(where: { color in !players.contains { $0.colorChoice == color } }) {
                players[i].colorChoice = free
            }
            used.insert(players[i].colorChoice)
        }
        return players
    }

    /// Quién aparece elegido al abrir la pantalla de jugar: los últimos que sigan existiendo y,
    /// en los huecos, perfiles libres, luego el bot (solo como rival) o un invitado.
    func defaultParticipants(for definition: GameDefinition, last: [Participant]) -> [Participant] {
        let count = definition.mode.playerCount
        let allowsBot = definition.supportsBots && definition.mode == .duel
        var slots: [Participant?] = Array(repeating: nil, count: count)
        var pending: [Participant] = []
        for (i, participant) in last.prefix(count).enumerated() {
            switch participant {
            case .profile(let id):
                if profile(id) != nil, !slots.contains(participant) { slots[i] = participant }
            case .bot:
                if allowsBot, i == 1 { slots[i] = participant } else if allowsBot { pending.append(participant) }
            case .guest:
                slots[i] = .guest(i + 1)
            }
        }
        // Un bot que quedó en el primer cuadro (se borró el perfil de al lado) vuelve a ser el rival.
        if count == 2, let bot = pending.first, slots[1] == nil { slots[1] = bot }
        for i in slots.indices where slots[i] == nil {
            if let free = profiles.first(where: { !slots.contains(.profile($0.id)) }) {
                slots[i] = .profile(free.id)
            } else {
                slots[i] = allowsBot && i == 1 ? .bot(.medium) : .guest(i + 1)
            }
        }
        return slots.compactMap { $0 }
    }

    func rememberParticipants(_ participants: [Participant], for key: String) {
        lastParticipants[key] = participants
        save()
    }

    // MARK: Resultados

    /// Registra un duelo (o partida de N jugadores). `winnerIndex == nil` es empate.
    func recordMatch(gameID: String, players: [Player], winnerIndex: Int?, scores: [Int]? = nil) {
        for (index, player) in players.enumerated() {
            guard let id = player.participant.profileID,
                  let i = profiles.firstIndex(where: { $0.id == id }) else { continue }
            var stats = profiles[i].stats(for: gameID)
            stats.plays += 1
            if let winnerIndex {
                if winnerIndex == index { stats.wins += 1 } else { stats.losses += 1 }
            } else {
                stats.draws += 1
            }
            profiles[i].stats[gameID] = stats
        }
        appendHistory(gameID: gameID, players: players, winnerIndex: winnerIndex, scores: scores)
    }

    /// Registra una partida de un jugador. Devuelve `true` si es récord nuevo.
    @discardableResult
    func recordSolo(gameID: String, player: Player, score: Int, higherIsBetter: Bool = true, level: String? = nil) -> Bool {
        var isRecord = false
        if let id = player.participant.profileID, let i = profiles.firstIndex(where: { $0.id == id }) {
            var stats = profiles[i].stats(for: gameID)
            stats.plays += 1
            func beats(_ best: Int?) -> Bool {
                guard let best else { return true }
                return higherIsBetter ? score > best : score < best
            }
            // Terminar en cero no es un récord que celebrar.
            isRecord = beats(stats.best(level: level)) && !(higherIsBetter && score <= 0)
            if let level, beats(stats.bestByLevel[level]) { stats.bestByLevel[level] = score }
            if beats(stats.bestScore) { stats.bestScore = score }
            profiles[i].stats[gameID] = stats
        }
        appendHistory(gameID: gameID, players: [player], winnerIndex: 0, scores: [score])
        return isRecord
    }

    private func appendHistory(gameID: String, players: [Player], winnerIndex: Int?, scores: [Int]?) {
        let record = MatchRecord(
            gameID: gameID,
            participants: players.map(\.participant),
            names: players.map(\.name),
            colors: players.map(\.colorChoice),
            winnerIndex: winnerIndex,
            scores: scores
        )
        history.insert(record, at: 0)
        if history.count > Self.historyLimit { history.removeLast(history.count - Self.historyLimit) }
        save()
    }

    func clearHistory() {
        history.removeAll()
        save()
    }

    /// Récord cara a cara entre dos perfiles (opcionalmente en un juego).
    func headToHead(_ a: UUID, _ b: UUID, gameID: String? = nil) -> (aWins: Int, bWins: Int, draws: Int) {
        var result = (aWins: 0, bWins: 0, draws: 0)
        for match in history where gameID == nil || match.gameID == gameID {
            let ids = match.participants.map(\.profileID)
            guard let ia = ids.firstIndex(of: a), let ib = ids.firstIndex(of: b) else { continue }
            if let winner = match.winnerIndex {
                if winner == ia { result.aWins += 1 } else if winner == ib { result.bWins += 1 }
            } else {
                result.draws += 1
            }
        }
        return result
    }

    // MARK: Persistencia

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return }
        do {
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
            profiles = snapshot.profiles
            history = snapshot.history
            lastParticipants = snapshot.lastParticipants ?? [:]
            if snapshot.damaged > 0 { backUpDamagedFile(fileURL) }
        } catch {
            // Si el archivo entero está dañado, se empieza de cero.
            backUpDamagedFile(fileURL)
        }
    }

    /// Copia del archivo dañado, con la fecha en el nombre para no pisar las anteriores.
    private func backUpDamagedFile(_ url: URL) {
        let stamp = Int(Date.now.timeIntervalSince1970)
        let backup = url.deletingPathExtension().appendingPathExtension("corrupt-\(stamp).json")
        try? FileManager.default.copyItem(at: url, to: backup)
    }

    private func save() {
        guard let fileURL else { return }
        let snapshot = Snapshot(profiles: profiles, history: history, lastParticipants: lastParticipants)
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            assertionFailure("No se pudo guardar: \(error)")
        }
    }
}
