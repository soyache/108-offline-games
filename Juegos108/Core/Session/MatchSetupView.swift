import SwiftUI

/// Antes de jugar: elegir quién se enfrenta (Matt vs Pedro, Matt vs Bot Difícil…).
struct MatchSetupView: View {
    let definition: GameDefinition
    var onStart: (GameSession) -> Void

    @Environment(ProfileStore.self) private var store
    @State private var slots: [Participant] = []
    @State private var showNewProfile = false
    @State private var newProfileSlot: Int?

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                header

                if definition.mode == .duel, slots.count == 2 {
                    HStack(alignment: .center, spacing: 10) {
                        slotPicker(0)
                        Text("VS")
                            .font(Theme.titleFont(26))
                            .foregroundStyle(Theme.accent)
                            .shadow(color: Theme.accent.opacity(0.6), radius: 8)
                        slotPicker(1)
                    }
                    headToHead
                } else if slots.count == 1 {
                    slotPicker(0)
                        .frame(maxWidth: 260)
                }

                rules
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            // Siempre visible, sin tener que deslizar (pantallas bajas, iPhone Duo abierto).
            Button {
                start()
            } label: {
                Label("¡A jugar!", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!isValid)
            .opacity(isValid ? 1 : 0.5)
            .frame(maxWidth: 420)
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(colors: [Theme.backgroundBottom.opacity(0), Theme.backgroundBottom.opacity(0.95)], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
        }
        .background(AppBackground())
        .navigationTitle(definition.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    newProfileSlot = nil
                    showNewProfile = true
                } label: {
                    Label("Nuevo jugador", systemImage: "person.badge.plus")
                }
            }
        }
        .sheet(isPresented: $showNewProfile) {
            ProfileEditorView(profile: nil) { created in
                if let created, let slot = newProfileSlot, slots.indices.contains(slot) {
                    slots[slot] = .profile(created.id)
                }
            }
        }
        .onAppear(perform: loadDefaults)
    }

    // MARK: Partes

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: definition.symbol)
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 92, height: 92)
                .background(
                    LinearGradient(colors: definition.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous)
                )
                .shadow(color: (definition.colors.first ?? .clear).opacity(0.5), radius: 16, y: 6)
            Text(definition.tagline)
                .font(.headline)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Cómo se juega", systemImage: "book.fill")
                .font(.headline)
                .foregroundStyle(.white)
            Text(definition.rules)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    @ViewBuilder private var headToHead: some View {
        if slots.count == 2, let a = slots[0].profileID, let b = slots[1].profileID {
            let record = store.headToHead(a, b, gameID: definition.id)
            let total = store.headToHead(a, b)
            VStack(spacing: 4) {
                Text("Cara a cara en \(definition.title): \(record.aWins) – \(record.bWins)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                Text("En todos los juegos: \(total.aWins) – \(total.bWins)\(total.draws > 0 ? " · \(total.draws) empates" : "")")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .cardStyle(cornerRadius: 14)
        }
    }

    private func slotPicker(_ index: Int) -> some View {
        let player = slots.indices.contains(index) ? store.resolve(slots[index]) : nil
        return Menu {
            Section("Jugadores") {
                ForEach(store.profiles) { profile in
                    let taken = slots.enumerated().contains { $0.offset != index && $0.element == .profile(profile.id) }
                    Button {
                        slots[index] = .profile(profile.id)
                    } label: {
                        Label(profile.name, systemImage: slots[index] == .profile(profile.id) ? "checkmark.circle.fill" : "person.fill")
                    }
                    .disabled(taken)
                }
                Button {
                    newProfileSlot = index
                    showNewProfile = true
                } label: {
                    Label("Crear jugador…", systemImage: "plus")
                }
                Button {
                    slots[index] = .guest(index + 1)
                } label: {
                    Label("Invitado", systemImage: "person.crop.circle.dashed")
                }
            }
            if definition.supportsBots, definition.mode == .duel, index == 1 {
                Section("Contra la computadora") {
                    ForEach(BotDifficulty.allCases) { difficulty in
                        Button {
                            slots[index] = .bot(difficulty)
                        } label: {
                            Label(difficulty.botName, systemImage: difficulty.symbol)
                        }
                    }
                }
            }
        } label: {
            VStack(spacing: 10) {
                if let player {
                    PlayerAvatar(player: player, size: 72)
                    Text(player.name)
                        .font(.system(.headline, design: .rounded).weight(.heavy))
                        .foregroundStyle(player.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let profileID = player.participant.profileID, let profile = store.profile(profileID) {
                        Text("\(profile.stats(for: definition.id).wins) victorias aquí · \(profile.totalWins) total")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .multilineTextAlignment(.center)
                    } else if player.isBot {
                        Text("Computadora")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.secondaryText)
                    } else {
                        Text("No guarda estadísticas")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Label("Cambiar", systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 190)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill((player?.color ?? .white).opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder((player?.color ?? .white).opacity(0.5), lineWidth: 1.5)
            )
        }
        .accessibilityLabel("Jugador \(index + 1): \(player?.name ?? "sin elegir")")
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
