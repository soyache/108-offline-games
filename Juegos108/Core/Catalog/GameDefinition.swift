import SwiftUI

/// Duelo (2 jugadores, uno puede ser bot) o un solo jugador.
enum GameMode: String, Codable, CaseIterable {
    case duel
    case solo

    var title: String {
        switch self {
        case .duel: "Duelos"
        case .solo: "Un jugador"
        }
    }

    var playerCount: Int {
        switch self {
        case .duel: 2
        case .solo: 1
        }
    }
}

enum GameCategory: String, Codable, CaseIterable {
    case board, arcade, sports, puzzle, cards, classic

    var title: String {
        switch self {
        case .board: "Mesa"
        case .arcade: "Arcade"
        case .sports: "Deportes"
        case .puzzle: "Puzzle"
        case .cards: "Cartas"
        case .classic: "Clásico"
        }
    }
}

/// Cómo se reparten los jugadores alrededor del teléfono en un duelo.
enum DuelSeating: String, Codable {
    /// Toda la pantalla es de quien tiene el turno y se voltea hacia el otro lado al cambiar (Tanques, Dardos).
    case turns
    /// Cada uno tiene su extremo de la pantalla, siempre mirando hacia su lado (Pong, Damas).
    case faceToFace
}

/// Dónde va el botón de salir durante la partida.
enum CloseButtonPlacement {
    /// Esquina superior izquierda (por defecto).
    case topLeading
    /// Donde la línea central de la cancha toca el borde (juegos a pantalla completa
    /// cara a cara, para no tapar la esquina de ningún jugador).
    case midline
}

/// Ficha de un juego en el catálogo. Cada juego expone UNA de estas en su `GameModule`.
struct GameDefinition: Identifiable {
    /// Identificador estable (se usa para guardar estadísticas). No cambiarlo nunca.
    let id: String
    let title: String
    let tagline: String
    /// SF Symbol para la tarjeta.
    let symbol: String
    /// Colores propios del juego (el primero se usa en estadísticas).
    let colors: [Color]
    let mode: GameMode
    let category: GameCategory
    var seating: DuelSeating = .turns
    /// Si se puede jugar contra la computadora (fácil, medio, difícil).
    let supportsBots: Bool
    /// Reglas cortas que se muestran antes de jugar.
    let rules: String
    /// Construye la vista del juego. Se llama una vez por ronda.
    let makeView: @MainActor (GameSession) -> AnyView
    var closeButton: CloseButtonPlacement = .topLeading
    /// Dibujo de 32 x 32 para el catálogo (letras de `PixelSprite`). Si es `nil` se busca en `GameSprites`.
    var sprite: [String]? = nil
}

/// Cada juego es un tipo que cumple este protocolo, en su propia carpeta `Games/<Nombre>/`.
protocol GameModule {
    static var definition: GameDefinition { get }
}
