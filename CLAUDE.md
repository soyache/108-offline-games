# 108 Juegos — guía para agentes

App iOS nativa (SwiftUI, sin dependencias, 100 % offline) con muchos juegos clásicos.
Prioridad: **duelos 1 vs 1** en el mismo teléfono (o contra bot fácil/medio/difícil), luego juegos de un jugador.
Optimizada para **iPhone Duo** (plegable) y funciona en cualquier iPhone con iOS 18+.

El usuario escribe en español: textos de la UI, comentarios y mensajes en español.

## Estructura

```
Juegos108/
  App/                 Punto de entrada y pestañas (Juegos, Jugadores, Historial)
  Core/
    Catalog/           GameDefinition, GameModule, GameRegistry (lista de juegos), CatalogView
    Profiles/          Profile, ProfileStore (JSON local), editor, estadísticas, historial
    Session/           GameSession (partida en curso), MatchSetupView (quién vs quién), GameHostView
    Duo/               FoldSupport: pliegue del iPhone Duo (FoldAwareSplit, proxy.foldFrame)
                       BarraDuo: barra lateral nativa con el Duo plegado (.barraDuo, \.barraLateral)
                       CaraACara: dos personas, una a cada lado del teléfono (TableroDuelo, .giraHacia)
                       Giro + PantallaConGiro: bloqueo y giro de la pantalla al jugar
    Input/             MultiTouchSurface (varios dedos a la vez)
    UI/                Theme, Haptics, PlayerAvatar, DuelHUD
    UI/Efectos/        Impacto (sacudida), Chispas, FxTablero, confeti
    Audio/             Sonido.play(.efecto): efectos de 8 bits calculados en código (Sfx)
    UI/Arcade/         Línea de diseño Arcade 80: letra, marcos, píxeles, dibujos
  Games/<Juego>/       Un juego = una carpeta autocontenida
Juegos108Tests/        Swift Testing (motores y store)
docs/GAME_TEMPLATE.md  Plantilla para un juego nuevo
docs/ARCADE_80.md      Guía de diseño (leer antes de dibujar nada)
```

El proyecto usa **carpetas sincronizadas** de Xcode 16+: cualquier archivo nuevo dentro de
`Juegos108/` o `Juegos108Tests/` entra al target solo. **No edites `project.pbxproj`** para agregar archivos.

## Cómo agregar un juego (trabajo en paralelo sin conflictos)

1. Crea `Juegos108/Games/<Nombre>/` y pon ahí TODO lo del juego (módulo, vista, motor, bot).
   Prefija los tipos con el nombre del juego (`PongEngine`, `DartsAI`…) para no chocar con otros.
2. Declara `enum <Nombre>Module: GameModule` con su `GameDefinition` (ver `docs/GAME_TEMPLATE.md`).
   El `id` es permanente: con él se guardan las estadísticas.
3. Añade UNA línea en `Core/Catalog/GameRegistry.swift`, en orden alfabético dentro de `duels` o `solo`.
   Es el único archivo compartido que debe tocar un juego nuevo.
4. Agrega pruebas del motor/bot en `Juegos108Tests/<Nombre>Tests.swift`.
5. No modifiques `Core/` salvo que sea necesario para todos; si lo haces, que sea aditivo y compatible.

## Contrato de un juego

La vista recibe un `GameSession`:
- `session.players` — `[Player]` con `name`, `color`, `isBot`, `botDifficulty`.
- `session.startingPlayerIndex` — quién empieza (alterna en cada revancha).
- Al terminar: `session.finish(winner: i, scores:)`, `session.finishDraw()` o `session.finishSolo(score:)`.
  La app muestra el resultado, cuenta victorias por perfil, guarda historial y ofrece revancha
  (recrea la vista del juego con `.id(round)`).
- El botón de salir lo pone `GameHostView`: arriba a la izquierda (deja el hueco con `.dejaEspacioSalir()`) o, con
  `closeButton: .midline` en la definición, sobre la línea central (canchas cara a cara a pantalla completa).
- Guarda el estado de la ronda en un objeto `@Observable` creado en el `init` de la vista raíz del juego
  (`@State private var game`), no en subvistas, para que sobreviva a doblar/desdoblar el teléfono.
- Bots: siempre el jugador que tenga `botDifficulty != nil`; nunca bloquees el hilo principal
  (usa `Task` + `guard await session.wait(.milliseconds(600)) else { return }` para "pensar").
- Nunca uses `Task.sleep` para turnos, bots o cerrar la ronda: `session.wait` se detiene en pausa y
  devuelve `false` si salieron de la partida. Los relojes usan `session.activeTime(from:to:)`.
- Dos jugadores nunca comparten color: crea la lista con `store.resolve([participantes])`.
- Arcade de un jugador con controles (naves, paletas, laberintos…): usa `SoloArcadeScreen(session:engine:mandos:)` de
  `Games/SoloArcadeKit`. Se juega como consola (`Consola.swift`): de pie, pantalla arriba y controles abajo; acostado,
  un mando a cada lado con la cancha en medio, aunque caiga sobre el pliegue. Elige los mandos según el juego
  (`ConsolaMandos(tipo:)`), nunca una cruceta:
  - `.palanca` + `botones`: se mueve en varias direcciones y además dispara o gira (naves, bloques).
  - `.dosPalancas`: solo direcciones, sin botones; una palanca de cada lado para cualquier mano (laberinto, serpiente).
  - `.deslizar("texto")`: solo va de lado; un área grande para deslizar y tocar (`padDrag`, `padTap`, `padDown` del motor).
  - `.todoToca`: un solo botón; sin controles, toda la pantalla se toca (`press/release(.action)` y `fieldAim`).
- Juegos en tiempo real: `TimelineView(.animation(paused: !session.isRunning))` + `Canvas`
  (`isRunning` es falso mientras se muestra "¿Salir de la partida?"; acota `dt` para no saltar al reanudar),
  con un motor `@MainActor final class` que hace `step(now:size:)` y `draw(_:size:)` (ver Pong).

## Dos personas: nadie pasa el teléfono (obligatorio)

En un duelo entre dos personas, el jugador 1 siempre está **enfrente** del jugador 0, al otro lado del teléfono.
Elige `seating` en la `GameDefinition` (`Core/Duo/CaraACara.swift`):
- `.faceToFace`: cada quien tiene su orilla mirando hacia él. Tableros: `TableroDuelo`. Otros: `MesaCaraACara`
  (se diseña como pantalla alta, jugador 0 abajo y 1 arriba; acostado se acuesta sola).
- `.turns`: solo si el juego tiene un arriba y un abajo (tanques, fichas que caen). Toda la pantalla se voltea
  hacia quien juega con `.giraHacia(game.current, en: session)`.
- Lo secreto (la flota de Naval) va oculto por defecto y se ve solo al arrastrar y mantener.
- Contra la computadora nada se voltea (`session.esEntreDosPersonas`).

Giro de la pantalla (`Core/Duo/Giro.swift`, opciones en Ajustes): al empezar la partida se bloquea.
Con el Duo **abierto** iOS ignora `supportedInterfaceOrientations` y rechaza los pedidos de giro: solo respeta
`prefersInterfaceOrientationLocked`, por eso las partidas se presentan con `.pantallaDeJuego` y no con
`fullScreenCover` (no hereda el entorno). Si iOS no gira, `GameHostView` gira la partida (`giroPropio`).
No cambies el arranque a `UIApplicationDelegate` puro: la app se cierra al ir al fondo después de actualizar.

Para probar (solo Debug): `-demo 1 -jugar <id> -dos 1` abre un duelo entre dos personas; `-modoGiro horizontal` fuerza el giro.

## iPhone Duo (obligatorio)

Fuente: "Preparing your app for iPhone Duo" (Apple, iOS 27.1 SDK / Xcode 27.1). El skill de Apple se
exporta con `xcrun agent skills export`.
- Nunca uses `UIScreen.main.bounds`, `UIDevice.current.orientation`, `userInterfaceIdiom`, ni tamaños
  fijos de iPhone. Calcula todo con el tamaño del contenedor (`GeometryReader`).
- Pantalla exterior compacta, interior grande; el pliegue es un `ReservedRegion` de tipo `.division`
  (activo solo medio doblado). Usa `FoldAwareSplit { tablero } secondary: { marcador }` para juegos
  por turnos, o `proxy.foldFrame` en juegos a pantalla completa para no poner controles encima.
- **Barra lateral nativa** (Duo plegado, `Core/Duo/BarraDuo.swift`): los botones de acción del juego van ahí,
  no encima del tablero. Descríbelos con `AccionBarra` y pásalos con `.barraDuo([...])`; "Salir" ya está puesto.
  Con `@Environment(\.barraLateral)` sabes si hay barra: si es `true`, no repitas esos botones en la pantalla;
  si es `false` (abierto u otro iPhone), dibújalos dentro del juego. `PuzzleHUD(actions:)` ya hace las dos cosas.
- Las cámaras son `.occlusion` (`proxy.occludedFrames`); respeta el safe area en HUD y controles.
- La app soporta todas las orientaciones y tamaños. Prueba: cerrado, abierto, libro, laptop, tienda.
- APIs de 27.1 van detrás de `if #available(iOS 27.1, *)`.

## Estilo

- **Arcade 80** (obligatorio, guía en `docs/ARCADE_80.md`): fondo negro, letra de píxeles `Arcade.font`,
  marcos rectos `.arcadeFrame`, colores de `Arcade`/`PlayerColor`, tableros y canchas con `.pixelated(3)`.
  Sin degradados, brillos, sombras, materiales ni esquinas redondas. `Haptics`, `Sonido` y un efecto visual en cada acción importante.
- Sin assets externos ni red: todo se dibuja con SwiftUI/Canvas o SF Symbols.
- Swift 5 mode, iOS 18 mínimo. Código y UI en español.

## Compilar

```
xcodebuild -project Juegos108.xcodeproj -scheme Juegos108 -destination 'generic/platform=iOS Simulator' build
xcodebuild -project Juegos108.xcodeproj -scheme Juegos108 -destination 'platform=iOS Simulator,name=<iPhone Duo o cualquier iPhone>' test
```
Requiere Xcode 27.1+ (por las APIs del iPhone Duo).
