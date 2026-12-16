import SwiftUI

/// Antes de jugar: elegir quién se enfrenta (Matt vs Pedro, Matt vs Bot Difícil…).
struct MatchSetupView: View {
    let definition: GameDefinition
    var onStart: (GameSession) -> Void

    @Environment(ProfileStore.self) private var store
    @State private var slots: [Participant] = []
    @State private var showNewProfile = false
    /// Cuadro para el que elige la lista (empieza en el rival).
    @State private var activeSlot = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { proxy in
            let fold = proxy.foldFrame
            let wide = fold?.isVerticalFold ?? (proxy.size.width > proxy.size.height * 1.1)
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    ArcadeIconButton(symbol: "chevron.left", name: "Volver") { dismiss() }
                    Spacer()
                }
                .overlay {
                    ArcadeTitle(definition.title, size: 33)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(definition.title)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 58)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                if wide {
                    // Con el teléfono como libro, cada columna queda en su mitad.
                    let gap = fold?.width ?? 0
                    let left = fold?.minX ?? proxy.size.width / 2
                    HStack(alignment: .top, spacing: gap) {
                        VStack(spacing: 0) {
                            ScrollView { VStack(spacing: 18) { slotsRow; headToHead; rules }.padding(16) }
                            playButton
                        }
                        .frame(width: left)
                        ScrollView { options.padding(16) }
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 18) { slotsRow; headToHead; options; rules }
                            .padding(16)
                            .frame(maxWidth: 560)
                            .frame(maxWidth: .infinity)
                    }
                    playButton
                }
            }
            .scrollIndicators(.hidden)
        }
        .background(AppBackground())
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $showNewProfile) {
            ProfileEditorView(profile: nil) { created in
                if let created, slots.indices.contains(activeSlot) {
                    slots[activeSlot] = .profile(created.id)
                }
            }
        }
        .onAppear(perform: loadDefaults)
    }

    // MARK: Partes

    /// Siempre visible, sin tener que deslizar (pantallas bajas, iPhone Duo abierto).
    private var playButton: some View {
        Button("▶ Jugar") { start() }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!isValid)
            .opacity(isValid ? 1 : 0.4)
            .frame(maxWidth: 420)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }

    private var slotsRow: some View {
        HStack(spacing: 12) {
            ForEach(slots.indices, id: \.self) { slotBox($0) }
        }
        .frame(maxWidth: slots.count == 1 ? 260 : .infinity)
    }

    /// Cuadro de un jugador. Al tocarlo, la lista de abajo elige para él.
    private func slotBox(_ index: Int) -> some View {
        let player = store.resolve(slots[index])
        let isActive = index == activeSlot
        return Button {
            Haptics.selection()
            activeSlot = index
        } label: {
            VStack(spacing: 9) {
                Text("Jugador \(index + 1)")
                    .font(Arcade.font(13))
                    .foregroundStyle(isActive ? .white : Arcade.gray)
                PlayerAvatar(player: player, size: 64)
                Text(player.name)
                    .font(Arcade.font(20))
                    .foregroundStyle(player.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(slotCaption(player))
                    .font(Arcade.font(10))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .arcadeFrame(isActive ? player.color : Arcade.darkGray, lineWidth: 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel("Jugador \(index + 1): \(player.name)")
        .accessibilityHint("Elegir quién juega aquí")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private func slotCaption(_ player: Player) -> String {
        if let id = player.participant.profileID, let profile = store.profile(id) {
            let stats = profile.stats(for: definition.id)
            if definition.mode == .solo { return stats.bestScore.map { "Récord \($0)" } ?? "Sin récord" }
            return stats.wins == 1 ? "1 victoria" : "\(stats.wins) victorias"
        }
        return player.isBot ? "Computadora" : "No guarda datos"
    }

    /// Menú de quién juega en el cuadro elegido.
    private var options: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("¿Quién es el jugador \(activeSlot + 1)?")
                .font(Arcade.font(13))
                .foregroundStyle(.white)
                .padding(.bottom, 8)
            ForEach(store.profiles) { profile in
                let taken = slots.enumerated().contains { $0.offset != activeSlot && $0.element == .profile(profile.id) }
                optionRow(profile.name, color: profile.color.color, value: .profile(profile.id))
                    .disabled(taken)
                    .opacity(taken ? 0.35 : 1)
            }
            if definition.supportsBots, definition.mode == .duel, activeSlot == 1 {
                ForEach(BotDifficulty.allCases) { difficulty in
                    optionRow(difficulty.botName, color: .white, value: .bot(difficulty))
                }
            }
            optionRow("Invitado", color: .white, value: .guest(activeSlot + 1))
            row("+ Nuevo jugador", color: Arcade.cyan, isOn: false) { showNewProfile = true }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .arcadeFrame(Arcade.blue, lineWidth: 4)
    }

    private func optionRow(_ title: String, color: Color, value: Participant) -> some View {
        let isOn = slots.indices.contains(activeSlot) && slots[activeSlot] == value
        return row(title, color: color, isOn: isOn) { slots[activeSlot] = value }
    }

    private func row(_ title: String, color: Color, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 10) {
                Text("▶").foregroundStyle(Arcade.red).opacity(isOn ? 1 : 0).accessibilityHidden(true)
                Text(title).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
            .font(Arcade.font(20))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cómo se juega")
                .font(Arcade.font(17))
                .foregroundStyle(Arcade.yellow)
            Text(definition.rules)
                .font(Arcade.body)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .arcadeFrame(Arcade.darkGray)
    }

    @ViewBuilder private var headToHead: some View {
        if slots.count == 2, let a = slots[0].profileID, let b = slots[1].profileID {
            let record = store.headToHead(a, b, gameID: definition.id)
            let total = store.headToHead(a, b)
            VStack(spacing: 6) {
                Text("Aquí van \(record.aWins) – \(record.bWins)")
                    .font(Arcade.font(17))
                    .foregroundStyle(.white)
                Text("En todo \(total.aWins) – \(total.bWins)\(total.draws > 0 ? " · \(total.draws) empates" : "")")
                    .font(Arcade.font(13))
                    .foregroundStyle(Theme.secondaryText)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
    }

    // MARK: Lógica

    private var isValid: Bool {
        guard slots.count == definition.mode.playerCount else { return false }
        let ids = slots.compactMap(\.profileID)
        return Set(ids).count == ids.count && Set(slots).count == slots.count
    }

    private var memoryKey: String { definition.mode.rawValue }

    private func loadDefaults() {
        guard slots.isEmpty else { return }
        let count = definition.mode.playerCount
        let validIDs = Set(store.profiles.map(\.id))
        var result = (store.lastParticipants[memoryKey] ?? []).filter { participant in
            switch participant {
            case .profile(let id): return validIDs.contains(id)
            case .bot: return definition.supportsBots
            case .guest: return true
            }
        }
        // Rellenar con perfiles no usados, luego bot o invitado.
        var unused = store.profiles.map { Participant.profile($0.id) }.filter { !result.contains($0) }
        while result.count < count {
            if !unused.isEmpty {
                result.append(unused.removeFirst())
            } else if definition.supportsBots, definition.mode == .duel, result.count == 1 {
                result.append(.bot(.medium))
            } else {
                result.append(.guest(result.count + 1))
            }
        }
        slots = Array(result.prefix(count))
        activeSlot = count - 1
    }

    private func start() {
        guard isValid else { return }
        Haptics.hit()
        store.rememberParticipants(slots, for: memoryKey)
        let players = slots.map { store.resolve($0) }
        onStart(GameSession(definition: definition, players: players, store: store))
    }
}

#Preview {
    NavigationStack {
        MatchSetupView(definition: TicTacToeModule.definition) { _ in }
    }
    .environment(ProfileStore.preview())
    .preferredColorScheme(.dark)
}
