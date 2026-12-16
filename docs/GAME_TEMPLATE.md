# Plantilla: juego nuevo

Antes de dibujar, lee `docs/ARCADE_80.md`: todos los juegos siguen la línea Arcade 80.

Copia esto en `Juegos108/Games/MiJuego/` (cambia `MiJuego` por el nombre real) y agrega
`MiJuegoModule.definition,` a `Core/Catalog/GameRegistry.swift` en orden alfabético.

## MiJuegoModule.swift

```swift
import SwiftUI

enum MiJuegoModule: GameModule {
    static let definition = GameDefinition(
        id: "mijuego",                       // permanente, en minúsculas
        title: "Mi Juego",
        tagline: "Frase corta para la tarjeta",
        symbol: "gamecontroller.fill",       // SF Symbol
        colors: [Color(hex: 0x4D8BFF), Color(hex: 0x7A3DFF)],
        mode: .duel,                         // .duel o .solo
        category: .board,
        seating: .faceToFace,                // o .turns: ver "Dos personas" en CLAUDE.md
        supportsBots: true,
        rules: "Explica en 2–4 frases cómo se juega.",
        makeView: { session in AnyView(MiJuegoView(session: session)) }
    )
}
```

## MiJuegoView.swift (duelo por turnos)

```swift
import SwiftUI

@MainActor
@Observable
final class MiJuegoGame {
    let session: GameSession
    private(set) var current: Int
    private(set) var isOver = false

    init(session: GameSession) {
        self.session = session
        self.current = session.startingPlayerIndex
    }

    func start() { runBotIfNeeded() }

    func humanMove(/* ... */) {
        guard !isOver, session.players[current].isHuman else { return }
        // aplicar jugada…
        endMoveOrFinish()
    }

    private func endMoveOrFinish() {
        // if gana { isOver = true; Task { guard await session.wait(.milliseconds(900)) else { return }; session.finish(winner: current) } }
        current = 1 - current
        runBotIfNeeded()
    }

    private func runBotIfNeeded() {
        guard !isOver, let difficulty = session.players[current].botDifficulty else { return }
        Task {
            guard await session.wait(.milliseconds(600)) else { return }
            // elegir jugada según `difficulty` (.easy / .medium / .hard) y aplicarla
            _ = difficulty
            endMoveOrFinish()
        }
    }
}

struct MiJuegoView: View {
    let session: GameSession
    @State private var game: MiJuegoGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: MiJuegoGame(session: session))
    }

    var body: some View {
        FoldAwareSplit {
            // Tablero: se adapta al espacio que le toque (lado del pliegue en iPhone Duo)
            Color.clear
        } secondary: {
            DuelHUD(session: session, activeIndex: game.isOver ? nil : game.current, message: "Turno de …")
                .dejaEspacioSalir()
        }
        .onAppear { game.start() }
    }
}
```

## Juego en tiempo real

Mira `Games/Pong/`: motor `@MainActor final class` con `step(now:size:)` y `draw(_:size:)`,
`TimelineView(.animation(paused: !session.isRunning))` + `Canvas`, y `MultiTouchSurface`
para que dos personas toquen a la vez.

## Pruebas

`Juegos108Tests/MiJuegoTests.swift` con Swift Testing (`import Testing`, `@testable import Juegos108`):
reglas, detección de victoria y que el bot difícil juegue bien.
