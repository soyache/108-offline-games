# 108 Juegos

Colección de juegos clásicos **offline** para iPhone, nativa en SwiftUI y optimizada para **iPhone Duo**.

- **Duelos 1 vs 1** en el mismo teléfono, o contra la computadora (Fácil, Medio, Difícil).
- **Perfiles** con nombre, color y emoji. Cada uno lleva sus victorias por juego y en total,
  más el récord cara a cara (por ejemplo, Matt 5 – 3 Pedro).
- Antes de cada partida eliges quién se enfrenta; la app recuerda la última pareja.
- Historial de partidas, revancha con un toque y marcador de la serie.
- Sin internet, sin cuentas, sin anuncios.

## Juegos

| Juego | Modo | Bot |
|---|---|---|
| Batalla naval | Duelo por turnos (pasa el teléfono) | Sí |
| Conecta 4 | Duelo por turnos | Sí |
| Damas | Duelo por turnos | Sí |
| Gato (X y 0) | Duelo por turnos | Sí |
| Ping Pong | Duelo cara a cara, multitáctil | Sí |
| Puntos y cajas | Duelo por turnos | Sí |
| Reversi | Duelo por turnos | Sí |
| Dardos 301 | Duelo por turnos | Sí |
| Air Hockey | Duelo cara a cara, multitáctil | Sí |
| Tanques | Duelo por turnos (artillería con viento) | Sí |
| Snake duelo | Duelo cara a cara (motos de luz) | Sí |
| Piedra, papel o tijera | Duelo cara a cara, elección secreta | Sí |
| Penales | Duelo cara a cara, tanda de 5 + muerte súbita | Sí |

Próximamente: más duelos, y clásicos de un jugador (bloques, laberinto, naves, ladrillos…).

## iPhone Duo

- La interfaz se adapta a la pantalla exterior y a la interior, en cualquier orientación.
- Cuando el teléfono está medio doblado, los juegos por turnos ponen el tablero de un lado del
  pliegue y el marcador del otro (`FoldAwareSplit`).
- Ping Pong usa toda la pantalla: cada jugador en un extremo y la red en el centro.

## Requisitos

- Xcode 27.1 o superior (SDK de iOS 27.1, por las APIs del pliegue).
- iOS 18 o superior en el dispositivo.

Abre `Juegos108.xcodeproj`, elige tu equipo en *Signing & Capabilities* y ejecuta en el simulador
de iPhone Duo o en tu teléfono.

## Para desarrolladores

Lee [CLAUDE.md](CLAUDE.md) (arquitectura y reglas) y [docs/GAME_TEMPLATE.md](docs/GAME_TEMPLATE.md)
(cómo agregar un juego). Cada juego vive en su propia carpeta `Juegos108/Games/<Nombre>/`
y se registra con una línea en `GameRegistry.swift`.
