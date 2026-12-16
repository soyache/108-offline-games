import SwiftUI

/// Batalla naval entre dos personas, como el juego de mesa: el teléfono en medio y cada quien en un
/// extremo, con su mitad de la pantalla mirando hacia su lado. Nadie tiene que pasar el teléfono.
///
/// En su mitad cada jugador ve el mar del rival, que es lo que los dos ya saben. Su propia flota queda
/// oculta después de acomodarla y solo se asoma mientras arrastra `BattleshipPeekSlider`.
struct BattleshipDuelView: View {
    let game: BattleshipGame
    @Environment(\.barraLateral) private var barraLateral

    var body: some View {
        GeometryReader { proxy in
            let seats = BattleshipSeats(size: proxy.size, fold: proxy.foldFrame)
            ForEach(0..<2, id: \.self) { player in
                let place = seats.places[player]
                BattleshipSeatView(game: game, player: player)
                    .padding(10)
                    // El botón de salir está en la esquina de arriba a la izquierda de la pantalla.
                    .padding(.bottom, player == seats.besideExit && !barraLateral ? 36 : 0)
                    .frame(width: place.size.width, height: place.size.height)
                    .rotationEffect(.degrees(place.angle))
                    .position(place.center)
            }
        }
    }
}

/// La mitad de cada jugador: centro en la pantalla, tamaño (ya visto desde su lado) y giro.
struct BattleshipSeats: Equatable {
    struct Place: Equatable {
        var center: CGPoint
        var size: CGSize
        var angle: Double
    }

    let places: [Place]
    /// Jugador que tiene el botón de salir junto a su orilla.
    let besideExit: Int

    /// Pantalla alta: jugador 0 abajo y jugador 1 arriba. Ancha: 0 a la izquierda y 1 a la derecha.
    /// Con el teléfono medio doblado, cada mitad queda de un lado del pliegue.
    init(size: CGSize, fold: CGRect?) {
        let isStacked = fold.map { !$0.isVerticalFold } ?? (size.height >= size.width)
        if isStacked {
            let top = max(0, fold?.minY ?? size.height / 2)
            let bottom = max(0, size.height - (fold?.maxY ?? size.height / 2))
            places = [
                Place(center: CGPoint(x: size.width / 2, y: size.height - bottom / 2), size: CGSize(width: size.width, height: bottom), angle: 0),
                Place(center: CGPoint(x: size.width / 2, y: top / 2), size: CGSize(width: size.width, height: top), angle: 180),
            ]
            besideExit = 1
        } else {
            let left = max(0, fold?.minX ?? size.width / 2)
            let right = max(0, size.width - (fold?.maxX ?? size.width / 2))
            places = [
                Place(center: CGPoint(x: left / 2, y: size.height / 2), size: CGSize(width: size.height, height: left), angle: 90),
                Place(center: CGPoint(x: size.width - right / 2, y: size.height / 2), size: CGSize(width: size.height, height: right), angle: -90),
            ]
            besideExit = 0
        }
    }
}

/// Lo que ve un jugador en su mitad: un mar, qué está pasando y su botón.
struct BattleshipSeatView: View {
    let game: BattleshipGame
    let player: Int
    @State private var isPeeking = false

    private var me: Player { game.session.players[player] }
    private var rival: Player { game.session.players[1 - player] }
    private var isMyTurn: Bool { game.phase == .battle && game.current == player }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            if w > h * 1.15 {
                let sea = max(0, min(h, w * 0.66))
                HStack(spacing: 14) {
                    board.frame(width: sea, height: sea)
                    VStack(spacing: 12) {
                        name
                        Spacer(minLength: 0)
                        status
                        Spacer(minLength: 0)
                        action
                    }
                    .frame(maxWidth: .infinity, maxHeight: sea)
                }
                .frame(width: w, height: h)
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        name
                        status
                    }
                    .frame(height: 44)
                    board.frame(width: max(0, min(w, h - 116)), height: max(0, min(w, h - 116)))
                    action.frame(height: 56)
                }
                .frame(width: w, height: h)
            }
        }
        .onChange(of: game.phase) { isPeeking = false }
    }

    // MARK: Mar

    @ViewBuilder private var board: some View {
        switch game.phase {
        case .placing(player) where game.curtainFor == nil:
            BattleshipFleetEditor(game: game, player: player)
        case .placing:
            BattleshipSeaView(grid: BattleshipGrid(ships: []), color: me.color, revealShips: false, label: "Mar oculto")
                .opacity(0.35)
                .allowsHitTesting(false)
        case .battle, .over:
            if isPeeking {
                BattleshipSeaView(
                    grid: game.grids[player], color: me.color, revealShips: true, fx: game.fx[player], label: "Tu flota"
                )
            } else {
                BattleshipSeaView(
                    grid: game.grids[1 - player],
                    color: rival.color,
                    revealShips: game.phase == .over,
                    lastShot: game.current == player ? game.lastShot?.cell : nil,
                    fx: game.fx[1 - player],
                    label: "Mar de \(rival.name)",
                    onTap: { game.tap($0, by: player) }
                )
                .opacity(isMyTurn || game.phase == .over ? 1 : 0.45)
            }
        }
    }

    // MARK: Textos

    private var name: some View {
        HStack(spacing: 8) {
            PlayerAvatar(player: me, size: 34)
            Text(me.name)
                .font(Arcade.font(17))
                .foregroundStyle(me.color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private var status: some View {
        VStack(spacing: 8) {
            Text(message)
                .font(Arcade.font(17))
                .foregroundStyle(isMyTurn ? Arcade.yellow : .white)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            if game.phase == .battle || game.phase == .over {
                Text("A flote\nRival: \(game.grids[1 - player].shipsAfloat)\nTú: \(game.grids[player].shipsAfloat)")
                    .font(Arcade.font(13))
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var message: String {
        switch game.phase {
        case .placing(player):
            if game.curtainFor != nil { return "Acomoda tu flota sin que \(rival.name) mire" }
            return game.canConfirm ? "Arrastra para mover, toca para girar" : "Los barcos no se pueden tocar"
        case .placing:
            return game.isFleetReady(player) ? "Flota lista. Falta \(rival.name)" : "\(rival.name) acomoda su flota. ¡No mires!"
        case .over:
            return game.current == player ? "¡Destruiste toda la flota!" : "Destruyeron toda tu flota"
        case .battle:
            guard let shot = game.lastShot else { return isMyTurn ? "¡Tu turno! Dispara" : "Turno de \(rival.name)" }
            switch shot.result {
            case .miss: return isMyTurn ? "Agua" : "Cayó al agua"
            case .hit: return isMyTurn ? "¡Tocado!" : "¡Te tocaron un barco!"
            case .sunk(let length): return isMyTurn ? "¡Barco de \(length) destruido!" : "¡Te destruyeron el barco de \(length)!"
            }
        }
    }

    // MARK: Botón

    @ViewBuilder private var action: some View {
        switch game.phase {
        case .placing(player):
            if game.curtainFor != nil {
                button("Empezar") { game.liftCurtain() }
            } else {
                button("¡Listo!") { game.confirmPlacement() }
                    .disabled(!game.canConfirm)
                    .opacity(game.canConfirm ? 1 : 0.4)
            }
        case .placing, .over:
            Color.clear.frame(height: 56)
        case .battle:
            BattleshipPeekSlider(color: me.color, isOpen: $isPeeking)
        }
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title) { withAnimation(.linear(duration: 0.14)) { action() } }
            .buttonStyle(PrimaryButtonStyle(color: me.color))
    }
}

/// Para asomarse a la flota propia hay que arrastrar la perilla hasta el otro lado y sostenerla ahí.
/// Un toque no basta y al soltar se esconde, así que no queda a la vista sin querer.
struct BattleshipPeekSlider: View {
    let color: Color
    @Binding var isOpen: Bool
    /// Vuelve a cero también si el sistema cancela el gesto.
    @GestureState private var drag: CGFloat = 0

    private static let height: CGFloat = 50

    var body: some View {
        GeometryReader { proxy in
            let travel = max(1, proxy.size.width - Self.height)
            let x = min(max(drag, 0), travel)
            ZStack(alignment: .leading) {
                Text(isOpen ? "Suelta:\nse oculta" : "Arrastra:\nver flota")
                    .font(Arcade.font(13))
                    .foregroundStyle(isOpen ? color : Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .padding(.leading, isOpen ? 8 : Self.height + 6)
                    .padding(.trailing, isOpen ? Self.height + 6 : 8)
                    .frame(width: proxy.size.width, height: Self.height)
                    .arcadeFrame(isOpen ? color : Arcade.darkGray)
                Text("»")
                    .font(Arcade.font(26))
                    .foregroundStyle(.black)
                    .frame(width: Self.height, height: Self.height)
                    .background(color)
                    .offset(x: x)
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .updating($drag) { value, drag, _ in drag = value.translation.width }
                    )
            }
            .onChange(of: x > travel * 0.7) { _, open in
                isOpen = open
                if open { Haptics.hit(); Sonido.play(.seleccion) } else { Haptics.tap() }
            }
        }
        .frame(height: Self.height)
        .onDisappear { isOpen = false }
        .accessibilityElement()
        .accessibilityLabel(isOpen ? "Tu flota está a la vista" : "Ver tu flota")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOpen.toggle() }
    }
}
