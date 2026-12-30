import SwiftUI

/// Pantalla completa que aloja cualquier juego: fondo, botón de salir, resultado y revancha.
struct GameHostView: View {
    let session: GameSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmExit = false

    private var giroPropio: Double { session.sePuedeGirar ? Giro.shared.giroPropio : 0 }

    var body: some View {
        // El `NavigationStack` está por la barra lateral del iPhone Duo plegado; en lo demás no se ve.
        NavigationStack {
            MesaDeJuego(session: session) { confirmExit = true }
                .conBarraDuo()
        }
        .overlay {
            if let outcome = session.outcome {
                ResultOverlay(session: session, outcome: outcome, onRematch: {
                    withAnimation(.linear(duration: 0.14)) { session.rematch() }
                }, onExit: exit)
                .transition(.opacity)
            }
        }
        .onChange(of: confirmExit || scenePhase == .background) { _, paused in
            session.setPaused(paused)
        }
        .animation(.linear(duration: 0.14), value: session.outcome)
        .arcadeDialog(
            "¿Salir de la partida?", isPresented: $confirmExit, message: "La ronda actual no se guardará.",
            confirm: "Salir", cancel: "Seguir", muestraAjustes: true, seGira: session.sePuedeGirar,
            giro: session.giroDelTurno + giroPropio
        ) { exit() }
        .scanlines()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { Giro.shared.empiezaPartida() }
        .onDisappear { Giro.shared.terminaPartida() }
    }

    private func exit() {
        session.abandon()
        dismiss()
    }

    /// Centro del botón de salir. Con el teléfono medio doblado se aparta del pliegue.
    static func closeButtonPosition(_ placement: CloseButtonPlacement, in size: CGSize, fold: CGRect?) -> CGPoint {
        var center: CGPoint
        switch placement {
        case .topLeading:
            center = CGPoint(x: 12 + 18, y: 6 + 18)
        case .midline:
            // La red/línea central: horizontal si la cancha es alta, vertical si es ancha.
            center = size.height >= size.width
                ? CGPoint(x: 6 + 18, y: size.height / 2)
                : CGPoint(x: size.width / 2, y: 6 + 18)
        }
        let half: CGFloat = 22
        if let fold {
            if fold.isVerticalFold, abs(center.x - fold.midX) < half + fold.width / 2 {
                center.x = fold.maxX + half + 4
            } else if !fold.isVerticalFold, abs(center.y - fold.midY) < half + fold.height / 2 {
                center.y = fold.maxY + half + 4
            }
        }
        return center
    }
}

/// El juego y su botón de salir, que con el Duo plegado pasa a la barra lateral.
private struct MesaDeJuego: View {
    let session: GameSession
    let onExit: () -> Void
    @Environment(\.barraLateral) private var barraLateral
    @Environment(\.accessibilityReduceMotion) private var quieto

    /// La barra del sistema no gira con la partida: si la app la gira por su cuenta, los botones van dentro del juego.
    private var enBarra: Bool {
        barraLateral && (!session.sePuedeGirar || Giro.shared.giroPropio == 0)
    }

    var body: some View {
        ZStack {
            AppBackground()
            GeometryReader { proxy in
                // Medio doblado cada mitad va de un lado del pliegue: ahí no se gira.
                let giro = session.sePuedeGirar && proxy.foldFrame == nil ? Giro.shared.giroNecesario(para: proxy.size) : 0
                // Los marcos van siempre (vacíos sin giro) para no reiniciar la partida al girarla.
                mesa
                    .rotationEffect(.degrees(session.giroDelTurno))
                    .animation(quieto ? nil : .linear(duration: 0.3), value: session.giroDelTurno)
                    .environment(\.giroDeMesa, giro)
                    .environment(\.barraLateral, enBarra)
                    .frame(width: giro == 0 ? nil : proxy.size.height, height: giro == 0 ? nil : proxy.size.width)
                    .rotationEffect(.degrees(giro))
                    .frame(width: giro == 0 ? nil : proxy.size.width, height: giro == 0 ? nil : proxy.size.height)
            }
        }
        // La barra lateral viene con un margen arriba que la pantalla plegada no necesita.
        .ignoresSafeArea(.container, edges: barraLateral ? .top : [])
        .barraDuo(
            enBarra ? [AccionBarra(titulo: "Salir de la partida", simbolo: "xmark", corto: "Salir", accion: onExit)] : [],
            lugar: .topBarLeading
        )
    }

    private var mesa: some View {
        ZStack {
            session.definition.makeView(session)
                .id(session.round)
                .recibeImpactos()
                .transition(.opacity)
        }
        .overlay {
            if session.isPlaying, !enBarra {
                GeometryReader { proxy in
                    closeButton
                        .position(GameHostView.closeButtonPosition(
                            session.definition.closeButton, in: proxy.size, fold: proxy.foldFrame
                        ))
                }
            }
        }
    }

    private var closeButton: some View {
        Button {
            Haptics.tap()
            Sonido.play(.toque)
            onExit()
        } label: {
            Text("X")
                .font(Arcade.font(20))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .arcadeFrame(.white)
                .padding(4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Salir de la partida")
    }
}

/// Tarjeta de fin de ronda.
struct ResultOverlay: View {
    let session: GameSession
    let outcome: GameOutcome
    var onRematch: () -> Void
    var onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            if celebra { ConfetiPixel() }

            GeometryReader { proxy in
                let giro = session.sePuedeGirar ? Giro.shared.giroNecesario(para: proxy.size) : 0
                let acostada = (proxy.size.width > proxy.size.height) == (giro == 0)
                Girado(grados: giro + session.giroDelResultado(acostada: acostada)) {
                    tarjeta.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var tarjeta: some View {
        VStack(spacing: 20) {
            header
            if session.players.count > 1 {
                SeriesScoreView(session: session)
            }
            VStack(spacing: 10) {
                Button(session.players.count > 1 ? "Revancha" : "Jugar otra vez", action: onRematch)
                    .buttonStyle(PrimaryButtonStyle())
                Button("Salir", action: onExit)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(24)
        .frame(maxWidth: 380)
        .arcadeFrame(frameColor, lineWidth: 4)
        .padding(24)
    }

    /// Hay confeti si ganó una persona o si cayó un récord.
    private var celebra: Bool {
        switch outcome {
        case .win(let index): session.players[index].isHuman
        case .draw: false
        case .solo(_, let isRecord): isRecord
        }
    }

    private var frameColor: Color {
        if case .win(let index) = outcome { return session.players[index].color }
        return Arcade.yellow
    }

    @ViewBuilder private var header: some View {
        switch outcome {
        case .win(let index):
            let player = session.players[index]
            VStack(spacing: 12) {
                PlayerAvatar(player: player, size: 84)
                Text(player.isBot ? "Gana \(player.name)" : "¡Gana \(player.name)!")
                    .font(Theme.titleFont(30))
                    .foregroundStyle(player.color)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Text(session.definition.title)
                    .font(Arcade.font(17))
                    .foregroundStyle(Theme.secondaryText)
            }
        case .draw:
            VStack(spacing: 12) {
                HStack(spacing: 18) {
                    ForEach(session.players.indices, id: \.self) { PlayerAvatar(player: session.players[$0], size: 66) }
                }
                Text("¡Empate!")
                    .font(Theme.titleFont(32))
                    .foregroundStyle(.white)
            }
        case .solo(let score, let isRecord):
            VStack(spacing: 10) {
                if isRecord {
                    Text("★ ¡Nuevo récord! ★")
                        .font(Arcade.font(20))
                        .foregroundStyle(Theme.accent)
                }
                PuntajeQueSube(total: score)
                Text("puntos")
                    .font(Arcade.font(17))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

/// El puntaje final cuenta desde cero, como en las máquinas.
struct PuntajeQueSube: View {
    let total: Int
    @State private var visto = 0
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        Text("\(visto)")
            .font(Theme.titleFont(64))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .accessibilityLabel("\(total)")
            .task {
                let pasos = min(18, abs(total))
                if !quieto, pasos > 1 {
                    for paso in 1..<pasos {
                        visto = total * paso / pasos
                        try? await Task.sleep(for: .milliseconds(38))
                        if Task.isCancelled { break }
                    }
                }
                visto = total
            }
    }
}

/// "Matt 2 – 1 Pedro"
struct SeriesScoreView: View {
    let session: GameSession

    var body: some View {
        HStack(spacing: 14) {
            if session.players.count == 2 {
                side(0)
                VStack(spacing: 2) {
                    Text("\(session.seriesWins[0]) – \(session.seriesWins[1])")
                        .font(Theme.titleFont(30))
                        .foregroundStyle(.white)
                    if session.seriesDraws > 0 {
                        Text("\(session.seriesDraws) empate\(session.seriesDraws == 1 ? "" : "s")")
                            .font(Arcade.font(10))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                side(1)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .cardStyle(cornerRadius: 18)
    }

    private func side(_ i: Int) -> some View {
        let p = session.players[i]
        return VStack(spacing: 4) {
            PlayerAvatar(player: p, size: 34)
            Text(p.name)
                .font(Arcade.font(13))
                .foregroundStyle(p.color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}
