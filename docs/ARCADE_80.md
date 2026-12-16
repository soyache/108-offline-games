# Línea de diseño: Arcade 80

Toda la app se ve como una máquina de los 80: pantalla negra, letra de píxeles, marcos rectos,
colores puros y dibujos de píxeles gordos. Todo juego nuevo la sigue.

## Reglas

1. **Fondo negro.** Nada de degradados, brillos, sombras difuminadas, materiales translúcidos ni esquinas redondas.
2. **Pocos colores y puros**, siempre de `Arcade`: `red`, `orange`, `yellow`, `green`, `cyan`, `blue`, `magenta`,
   `gray`, blanco y negro. Para rellenos grandes: `darkBlue`, `darkGreen`, `darkRed`, `darkGray`.
   Los elementos de cada jugador usan `player.color`.
3. **Letra de píxeles** con `Arcade.font(tamaño)` (o `Theme.titleFont`, que es la misma). Tamaños recomendados:
   10, 13, 17, 20, 27, 33, 40, 50. Se ve siempre en mayúsculas y tiene acentos, Ñ, ¿ y ¡.
   Solo los párrafos largos usan `Arcade.body`.
4. **Formas en píxeles.** Canchas, tableros y fichas llevan `.pixelated(3)`.
5. **Movimiento seco**: parpadeos y cambios de golpe; sin rebotes ni crecimientos suaves.
6. Los botones miden 44 pt como mínimo, y la información no depende solo del color.

## Piezas (`Juegos108/Core/UI/Arcade/`)

| Pieza | Para qué |
|---|---|
| `Arcade.font(17)` | Letra de píxeles (sirve en `Text` y en `Canvas`) |
| `.arcadeFrame(color, lineWidth:, fill:)` | Marco recto; `cardStyle()` es lo mismo en azul |
| `.pixelated(3)` | Vuelve píxeles de 3 pt cualquier `Canvas` o tablero |
| `PixelSprite(rows:, tint:)` | Dibujo escrito con letras, una por píxel |
| `ArcadeSymbol(systemName:)` | SF Symbol hecho píxeles |
| `ArcadeLabel("Texto", systemImage:)` | Sustituye a `Label` |
| `ArcadeTitle("PONG", size: 33)` | Título amarillo con sombra roja |
| `ArcadeIconButton`, `PrimaryButtonStyle`, `SecondaryButtonStyle` | Botones |
| `.arcadeDialog(...)` | Sustituye a `alert` y `confirmationDialog` |
| `PlayerAvatar`, `DuelHUD`, `PuzzleHUD` | Ya vienen con el estilo |

Las líneas de televisor (`.scanlines()`) ya las ponen la app y `GameHostView`: no las agregues en tu juego.

## Cómo usar `.pixelated`

```swift
// Juego en tiempo real: dos Canvas dentro del mismo TimelineView (ver Games/Pong/PongView.swift).
TimelineView(.animation(paused: !session.isRunning)) { timeline in
    ZStack {
        Canvas { ctx, size in
            engine.step(now: timeline.date, size: size)
            engine.draw(ctx, size: size)          // formas
        }
        .pixelated(4)
        Canvas { [date = timeline.date] ctx, size in
            _ = date                              // para que se redibuje en cada cuadro
            engine.drawText(ctx, size: size)      // textos nítidos: ctx.arcadeText("GOL", size: 33, at: p)
        }
    }
}
```

- Va sobre la vista que dibuja, no sobre toda la pantalla del juego.
- Los textos de menos de 30 pt van por fuera.
- Los trazos deben medir al menos 3 pt o desaparecen.
- Usa 3 en general; 4 o 5 si quieres un aspecto más tosco.

## Dibujo para el catálogo

Pon en tu `GameDefinition` un dibujo de 32 x 32 (32 cadenas de 32 letras):

```swift
makeView: { session in AnyView(MiJuegoView(session: session)) },
sprite: [
    "................................",
    "...........RRRR.................",
    // … 32 filas
]
```

Letras: `.` vacío, `W` blanco, `R` rojo, `Y` amarillo, `B` azul, `C` cian, `G` verde, `O` naranja,
`M` magenta, `A` gris, `K` negro, `P` color del jugador. Sin dibujo se usa el `symbol` hecho píxeles.

## Revisar pantallas rápido

En compilaciones de desarrollo (`App/DebugLaunch.swift`):

```
xcrun simctl launch <dispositivo> com.soyache.juegos108 -demo 1 -jugar pong
```

`-demo 1` usa jugadores de ejemplo, `-jugar <id>` empieza una partida y `-abrir <id>` abre la pantalla previa.

## La letra

`Juegos108/Recursos/Arcade108.ttf` es propia. Para agregar o corregir una letra, edita la cuadrícula de 5 x 7 en
`herramientas/generar_letra_arcade.py` y ejecútalo.

## Juegos que usan `SoloArcadeKit`

- El motor dibuja en dos pasadas: `draw(_:)` solo figuras (sale pixelado) y `drawText(_:)` para
  letreros, puntos flotantes y `SoloArcadeDraw.banner` (sale nítido). Ambos usan las mismas coordenadas.
- `SoloArcadeScreen(session:engine:frameColor:)` recibe un solo color para el marco.
- Líneas de menos de 3 pt desaparecen a ratos al pixelar: usa puntos de 4 × 4 para las rejillas.

## Columnas angostas (iPhone Duo cerrado)

Con el teléfono cerrado el marcador mide unos 170 pt de ancho. `DuelHUD` y `PuzzleHUD` ya se acomodan solos.
Si haces un marcador propio, usa `ViewThatFits(in: .horizontal)` con una versión en renglón
(`.frame(idealWidth: 260, maxWidth: .infinity)`) y otra en columna.
