import SwiftUI

/// Lista de jugadores del teléfono con sus victorias.
struct ProfilesView: View {
    @Environment(ProfileStore.self) private var store
    @State private var showEditor = false

    private var ranked: [Profile] {
        store.profiles.sorted { ($0.totalWins, $1.name) > ($1.totalWins, $0.name) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.profiles.isEmpty {
                    ContentUnavailableView {
                        Label("Sin jugadores", systemImage: "person.2.slash")
                    } description: {
                        Text("Crea un perfil para cada persona que juega en este teléfono. Cada uno lleva su color y su cuenta de victorias.")
                    } actions: {
                        Button("Crear jugador") { showEditor = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(ranked.enumerated()), id: \.element.id) { rank, profile in
                                NavigationLink(value: profile.id) {
                                    ProfileRow(profile: profile, rank: rank + 1)
                                }
                                .buttonStyle(CardPressStyle())
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: 700)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .background(AppBackground())
            .navigationTitle("Jugadores")
            .navigationDestination(for: UUID.self) { id in
                ProfileDetailView(profileID: id)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showEditor = true
                    } label: {
                        Label("Nuevo jugador", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showEditor) {
                ProfileEditorView(profile: nil) { _ in }
            }
        }
    }
}

struct ProfileRow: View {
    let profile: Profile
    var rank: Int?

    var body: some View {
        HStack(spacing: 14) {
            if let rank {
                Text("\(rank)")
                    .font(Theme.titleFont(18))
                    .foregroundStyle(rank == 1 ? Theme.accent : Theme.secondaryText)
                    .frame(width: 24)
            }
            PlayerAvatar(profile: profile, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(profile.name)
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(.white)
                Text("\(profile.totalPlays) partidas · \(profile.totalLosses) derrotas")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            VStack(spacing: 0) {
                Text("\(profile.totalWins)")
                    .font(Theme.titleFont(28))
                    .foregroundStyle(profile.color.color)
                Text("victorias")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(14)
        .cardStyle()
    }
}

/// Estadísticas de un jugador por juego y contra cada rival.
struct ProfileDetailView: View {
    let profileID: UUID
    @Environment(ProfileStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showEditor = false
    @State private var confirmDelete = false
    @State private var confirmReset = false

    var body: some View {
        Group {
            if let profile = store.profile(profileID) {
                content(profile)
            } else {
                ContentUnavailableView("Jugador eliminado", systemImage: "person.slash")
            }
        }
        .background(AppBackground())
    }

    private func content(_ profile: Profile) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 10) {
                    PlayerAvatar(profile: profile, size: 96)
                    Text(profile.name)
                        .font(Theme.titleFont(32))
                        .foregroundStyle(.white)
                    HStack(spacing: 22) {
                        stat("\(profile.totalWins)", "victorias", profile.color.color)
                        stat("\(profile.totalLosses)", "derrotas", .white)
                        stat("\(profile.totalDraws)", "empates", .white)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Por juego").font(.headline).foregroundStyle(.white)
                    ForEach(GameRegistry.all) { game in
                        let s = profile.stats(for: game.id)
                        HStack {
                            Image(systemName: game.symbol)
                                .frame(width: 28)
                                .foregroundStyle(game.colors.first ?? .white)
                            Text(game.title).foregroundStyle(.white)
                            Spacer()
                            if game.mode == .solo {
                                Text(s.bestScore.map { "Récord \($0)" } ?? "—")
                                    .foregroundStyle(Theme.secondaryText)
                            } else {
                                Text("\(s.wins) G · \(s.losses) P · \(s.draws) E")
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(16)
                .cardStyle()

                let rivals = store.profiles.filter { $0.id != profile.id }
                if !rivals.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Cara a cara").font(.headline).foregroundStyle(.white)
                        ForEach(rivals) { rival in
                            let h = store.headToHead(profile.id, rival.id)
                            HStack {
                                PlayerAvatar(profile: rival, size: 28)
                                Text("vs \(rival.name)").foregroundStyle(.white)
                                Spacer()
                                Text("\(h.aWins) – \(h.bWins)")
                                    .monospacedDigit()
                                    .foregroundStyle(h.aWins >= h.bWins ? profile.color.color : rival.color.color)
                            }
                            .font(.subheadline.weight(.bold))
                        }
                    }
                    .padding(16)
                    .cardStyle()
                }

                VStack(spacing: 10) {
                    Button("Reiniciar estadísticas") { confirmReset = true }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("Eliminar jugador", role: .destructive) { confirmDelete = true }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(16)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showEditor = true
                } label: {
                    Label("Editar", systemImage: "pencil")
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            ProfileEditorView(profile: profile) { _ in }
        }
        .confirmationDialog("¿Eliminar a \(profile.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) {
                store.deleteProfile(profile.id)
                dismiss()
            }
        } message: {
            Text("Se borran su perfil y sus estadísticas. El historial de partidas se conserva.")
        }
        .confirmationDialog("¿Reiniciar las estadísticas de \(profile.name)?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reiniciar", role: .destructive) { store.resetStats(for: profile.id) }
        }
    }

    private func stat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 0) {
            Text(value).font(Theme.titleFont(26)).foregroundStyle(color)
            Text(label).font(.caption.weight(.bold)).foregroundStyle(Theme.secondaryText)
        }
    }
}
