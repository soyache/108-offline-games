#if DEBUG
import Foundation

/// Atajos para revisar pantallas desde la terminal (solo en compilaciones de desarrollo):
///
///     xcrun simctl launch <dispositivo> <bundle id> -demo 1 -jugar pong
///
/// - `-demo 1`: usa jugadores de ejemplo y no toca los datos guardados.
/// - `-abrir <id>`: abre la pantalla previa de ese juego.
/// - `-jugar <id>`: empieza una partida (los duelos, contra el bot medio).
/// - `-nivel easy|medium|hard`: en los rompecabezas, se salta la pantalla de dificultad.
/// - `-seccion Perfil|Tabla`: abre esa sección.
@MainActor
enum DebugLaunch {
    static var isDemo: Bool { UserDefaults.standard.bool(forKey: "demo") }
    static var setupID: String? { UserDefaults.standard.string(forKey: "abrir") }
    static var section: String? { UserDefaults.standard.string(forKey: "seccion") }

    static var level: String? { UserDefaults.standard.string(forKey: "nivel") }

    static func session(store: ProfileStore) -> GameSession? {
        guard let id = UserDefaults.standard.string(forKey: "jugar"),
              let definition = GameRegistry.definition(id: id) else { return nil }
        let first: Participant = store.profiles.first.map { .profile($0.id) } ?? .guest(1)
        let slots: [Participant] = definition.mode == .solo ? [first] : [first, definition.supportsBots ? .bot(.medium) : .guest(2)]
        return GameSession(definition: definition, players: slots.map { store.resolve($0) }, store: isDemo ? nil : store)
    }
}
#endif
