import SwiftUI

/// Paleta fija de colores de jugador. Se guarda por nombre para que sea estable entre versiones.
enum PlayerColor: String, Codable, CaseIterable, Identifiable {
    case rojo, naranja, amarillo, lima, verde, menta, cian, azul, indigo, morado, rosa, blanco

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .rojo: Color(hex: 0xFF2E4D)
        case .naranja: Color(hex: 0xFF8A00)
        case .amarillo: Color(hex: 0xFFE100)
        case .lima: Color(hex: 0xB6FF00)
        case .verde: Color(hex: 0x00D05A)
        case .menta: Color(hex: 0x3DFFC0)
        case .cian: Color(hex: 0x22E0FF)
        case .azul: Color(hex: 0x3D6BFF)
        case .indigo: Color(hex: 0x7A5CFF)
        case .morado: Color(hex: 0xB44DFF)
        case .rosa: Color(hex: 0xFF4FD0)
        case .blanco: Color(hex: 0xFFFFFF)
        }
    }

    var name: String {
        switch self {
        case .rojo: "Rojo"
        case .naranja: "Naranja"
        case .amarillo: "Amarillo"
        case .lima: "Lima"
        case .verde: "Verde"
        case .menta: "Menta"
        case .cian: "Cian"
        case .azul: "Azul"
        case .indigo: "Índigo"
        case .morado: "Morado"
        case .rosa: "Rosa"
        case .blanco: "Blanco"
        }
    }
}

/// Estadísticas de un perfil en un juego concreto.
/// `bestScore` sirve para los juegos de un jugador (récord).
struct GameStats: Codable, Hashable {
    var wins: Int = 0
    var losses: Int = 0
    var draws: Int = 0
    var plays: Int = 0
    var bestScore: Int?
    /// Récord de cada dificultad, en los juegos que la tienen (`PuzzleLevel.rawValue`).
    var bestByLevel: [String: Int] = [:]

    init() {}

    /// Récord del juego, o el de una dificultad.
    func best(level: String?) -> Int? { level.map { bestByLevel[$0] } ?? bestScore }

    // Decodificación tolerante: si en el futuro se agregan campos, los datos viejos siguen cargando.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try c.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        draws = try c.decodeIfPresent(Int.self, forKey: .draws) ?? 0
        plays = try c.decodeIfPresent(Int.self, forKey: .plays) ?? (wins + losses + draws)
        bestScore = try c.decodeIfPresent(Int.self, forKey: .bestScore)
        bestByLevel = try c.decodeIfPresent([String: Int].self, forKey: .bestByLevel) ?? [:]
    }
}

/// Un jugador guardado en el teléfono (Matt, Pedro, ...).
struct Profile: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var color: PlayerColor
    var emoji: String = ""
    /// Estadísticas por `GameDefinition.id`.
    var stats: [String: GameStats] = [:]
    var createdAt: Date = .now

    init(name: String, color: PlayerColor, emoji: String = "") {
        self.name = name
        self.color = color
        self.emoji = emoji
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        color = (try? c.decode(PlayerColor.self, forKey: .color)) ?? .azul
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? ""
        stats = try c.decodeIfPresent([String: GameStats].self, forKey: .stats) ?? [:]
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
    }

    func stats(for gameID: String) -> GameStats { stats[gameID] ?? GameStats() }

    var totalWins: Int { stats.values.reduce(0) { $0 + $1.wins } }
    var totalLosses: Int { stats.values.reduce(0) { $0 + $1.losses } }
    var totalDraws: Int { stats.values.reduce(0) { $0 + $1.draws } }
    var totalPlays: Int { stats.values.reduce(0) { $0 + $1.plays } }
}

/// Dificultad de la computadora.
enum BotDifficulty: String, Codable, CaseIterable, Identifiable {
    case easy, medium, hard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Medio"
        case .hard: "Difícil"
        }
    }

    var botName: String { "Bot \(title)" }

    var symbol: String {
        switch self {
        case .easy: "tortoise.fill"
        case .medium: "hare.fill"
        case .hard: "bolt.fill"
        }
    }

    var playerColor: PlayerColor {
        switch self {
        case .easy: .menta
        case .medium: .naranja
        case .hard: .rojo
        }
    }
}

/// Quién ocupa un lugar en una partida.
enum Participant: Codable, Hashable {
    case profile(UUID)
    case bot(BotDifficulty)
    case guest(Int)

    var isBot: Bool {
        if case .bot = self { return true }
        return false
    }

    var profileID: UUID? {
        if case .profile(let id) = self { return id }
        return nil
    }
}

/// Jugador ya resuelto para una partida. Es lo que reciben los juegos.
struct Player: Identifiable, Hashable {
    let id: String
    let name: String
    var colorChoice: PlayerColor
    let emoji: String
    let participant: Participant

    var color: Color { colorChoice.color }
    var isBot: Bool { participant.isBot }
    var isHuman: Bool { !participant.isBot }

    var botDifficulty: BotDifficulty? {
        if case .bot(let d) = participant { return d }
        return nil
    }
}
