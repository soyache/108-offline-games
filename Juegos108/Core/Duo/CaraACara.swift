import SwiftUI

// MARK: - Dos personas, una a cada lado del teléfono
//
// Regla del proyecto: en un duelo entre dos personas nadie pasa ni gira el teléfono. El jugador 1
// siempre está enfrente del jugador 0. Hay dos maneras de lograrlo, según `DuelSeating`:
//
// - `.faceToFace`: cada quien tiene su parte de la pantalla mirando hacia su lado, todo el tiempo.
//   Usa `MesaCaraACara` (o `TableroDuelo`, que ya la trae, para juegos de tablero).
// - `.turns`: toda la pantalla es de quien tiene el turno y se voltea 180° al cambiar. Para juegos
//   con un arriba y un abajo (tanques, fichas que caen, dardos). Usa `.giraHacia(game.current, en: session)`.
//
// Contra la computadora no cambia nada: la pantalla es de la única persona.

extension EnvironmentValues {
    /// Jugador que tiene el botón de salir en su esquina dentro de `MesaCaraACara`, o `nil` si nadie.
    @Entry var ladoDeSalir: Int?
    /// Grados que está girado el contenido por `MesaCaraACara` y `Giro.giroPropio`.
    @Entry var giroDeMesa: Double = 0
}

/// Dibuja el contenido girado un múltiplo de 90°, con el tamaño que le toca visto desde ese lado.
struct Girado<Content: View>: View {
    let grados: Double
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            let deLado = Int(grados) % 180 != 0
            content
                .frame(width: deLado ? proxy.size.height : proxy.size.width, height: deLado ? proxy.size.width : proxy.size.height)
                .rotationEffect(.degrees(grados))
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }
}

/// Mesa para dos, con un jugador en cada extremo del lado largo. El contenido se diseña una sola vez,
/// como pantalla alta: jugador 0 abajo y jugador 1 arriba (girado 180° por el propio contenido).
/// Con el teléfono acostado, la mesa entera se acuesta: jugador 0 a la izquierda y jugador 1 a la derecha.
struct MesaCaraACara<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.barraLateral) private var barraLateral
    @Environment(\.giroDeMesa) private var giroDeAfuera

    var body: some View {
        GeometryReader { proxy in
            let acostada = Self.estaAcostada(proxy.size, fold: proxy.foldFrame)
            Girado(grados: acostada ? 90 : 0) { content }
                .environment(\.giroDeMesa, giroDeAfuera + (acostada ? 90 : 0))
                // Salir está arriba a la izquierda de la pantalla.
                .environment(\.ladoDeSalir, barraLateral ? nil : (acostada ? 0 : 1))
        }
    }

    static func estaAcostada(_ size: CGSize, fold: CGRect?) -> Bool {
        fold?.isVerticalFold ?? (size.width > size.height)
    }
}

/// Juego de tablero: entre dos personas, el tablero en medio y el marcador de cada quien en su orilla,
/// mirando hacia su lado. Contra la computadora o medio doblado, tablero y `DuelHUD` como siempre.
struct TableroDuelo<Tablero: View>: View {
    let session: GameSession
    var activeIndex: Int?
    var detail: (Int) -> String = { _ in "" }
    var caption: (Int) -> String = { _ in "" }
    var message: String?
    var margen: CGFloat = 14
    @ViewBuilder var tablero: Tablero

    /// Alto mínimo del marcador de cada lado.
    private static var orilla: CGFloat { 78 }

    var body: some View {
        GeometryReader { proxy in
            if session.esEntreDosPersonas, proxy.foldFrame == nil {
                MesaCaraACara {
                    GeometryReader { mesa in
                        let lado = max(0, min(mesa.size.width, mesa.size.height - Self.orilla * 2))
                        let orilla = max(0, (mesa.size.height - lado) / 2)
                        VStack(spacing: 0) {
                            marcador(1).frame(height: orilla).rotationEffect(.degrees(180))
                            tablero
                                .padding(margen)
                                .frame(width: lado, height: lado)
                            marcador(0).frame(height: orilla)
                        }
                        .frame(width: mesa.size.width, height: mesa.size.height)
                    }
                }
            } else {
                FoldAwareSplit {
                    tablero.padding(margen)
                } secondary: {
                    DuelHUD(session: session, activeIndex: activeIndex, detail: detail, caption: caption, message: message)
                        .dejaEspacioSalir()
                }
            }
        }
    }

    private func marcador(_ i: Int) -> some View {
        MarcadorDeLado(
            player: session.players[i], isActive: activeIndex == i, seriesWins: session.seriesWins[i],
            detail: detail(i), caption: caption(i), message: message, jugador: i
        )
    }
}

/// Marcador de un solo jugador para su orilla de la mesa.
private struct MarcadorDeLado: View {
    let player: Player
    let isActive: Bool
    let seriesWins: Int
    let detail: String
    let caption: String
    let message: String?
    let jugador: Int
    @Environment(\.ladoDeSalir) private var ladoDeSalir

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 14) {
                tarjeta(avatar: 50, letra: 25, numero: 40)
                aviso(20)
            }
            VStack(spacing: 8) {
                tarjeta(avatar: 36, letra: 17, numero: 33)
                aviso(17)
            }
            tarjeta(avatar: 36, letra: 17, numero: 27)
        }
        .padding(.horizontal, ladoDeSalir == jugador ? 54 : 14)
        .padding(.vertical, 4)
        .frame(maxWidth: 560, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
    }

    private func tarjeta(avatar: CGFloat, letra: CGFloat, numero: CGFloat) -> some View {
        HStack(spacing: 10) {
            PlayerAvatar(player: player, size: avatar)
            VStack(alignment: .leading, spacing: 3) {
                Text(player.name)
                    .font(Arcade.font(letra))
                    .foregroundStyle(player.color)
                    .minimumScaleFactor(0.5)
                Text(isActive ? "▶ Tu turno" : "Ganó \(seriesWins)")
                    .font(Arcade.font(13))
                    .foregroundStyle(isActive ? .white : Arcade.gray)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            if !detail.isEmpty {
                VStack(spacing: 2) {
                    Text(detail)
                        .font(Arcade.font(numero))
                        .foregroundStyle(isActive ? .white : player.color)
                    if !caption.isEmpty {
                        Text(caption).font(Arcade.font(13)).foregroundStyle(Theme.secondaryText)
                    }
                }
                .fixedSize()
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
        .padding(10)
        .arcadeFrame(isActive ? player.color : Arcade.darkGray, lineWidth: isActive ? 4 : 3)
        .accessibilityElement(children: .combine)
        .accessibilityValue("Ganó \(seriesWins) en la serie")
    }

    @ViewBuilder private func aviso(_ letra: CGFloat) -> some View {
        if let message, !message.isEmpty {
            Text(message)
                .font(Arcade.font(letra))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    /// Voltea toda la pantalla hacia quien tiene el turno (solo entre dos personas, ver `DuelSeating.turns`).
    /// `espera` deja ver cómo termina la jugada antes de voltear.
    func giraHacia(_ turno: Int, en session: GameSession, espera: Duration = .milliseconds(250)) -> some View {
        modifier(GiraHacia(turno: turno, session: session, espera: espera))
    }
}

private struct GiraHacia: ViewModifier {
    let turno: Int
    let session: GameSession
    let espera: Duration
    @State private var empezo = false

    func body(content: Content) -> some View {
        content.task(id: turno) {
            if empezo { guard await session.wait(espera) else { return } }
            empezo = true
            session.mirar(a: turno)
        }
    }
}

extension GameSession {
    /// Giro de la pantalla completa en los juegos que se voltean por turnos.
    var giroDelTurno: Double {
        esEntreDosPersonas && definition.seating == .turns && ladoActivo == 1 ? 180 : 0
    }

    /// Con cada quien en su orilla la mesa ya sigue el lado largo del teléfono: girarla no cambia nada.
    var sePuedeGirar: Bool { !esEntreDosPersonas || definition.seating == .turns }

    /// Giro del resultado: mira a quien ganó. En un empate, a quien jugó al último.
    func giroDelResultado(acostada: Bool) -> Double {
        guard esEntreDosPersonas, let outcome else { return 0 }
        guard case .win(let ganador) = outcome else { return giroDelTurno }
        if definition.seating == .turns || !acostada { return ganador == 1 ? 180 : 0 }
        return ganador == 1 ? -90 : 90
    }
}
