import SwiftUI

/// Lista de jugadores del teléfono con sus victorias.
struct ProfilesView: View {
    @Environment(ProfileStore.self) private var store
    @Binding var path: [UUID]
    @State private var showEditor = false

    private var ranked: [Profile] {
        store.profiles.sorted { ($0.totalWins, $1.name) > ($1.totalWins, $0.name) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ArcadeHeader(title: "Jugadores") {
                    ArcadeIconButton(symbol: "plus", name: "Nuevo jugador", color: Arcade.cyan) { showEditor = true }
                }
                if store.profiles.isEmpty {
                    ArcadeEmptyState(
                        title: "Sin jugadores",
                        message: "Crea un perfil para cada persona que juega en este teléfono. Cada uno lleva su color y su cuenta de victorias.",
                        button: "Crear jugador"
                    ) { showEditor = true }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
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
                    .scrollIndicators(.hidden)
                }
            }
            .background(AppBackground())
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                ProfileDetailView(profileID: id)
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
            VStack(alignment: .leading, spacing: 8) {
                Text(profile.name)
                    .font(Arcade.font(20))
                    .foregroundStyle(profile.color.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("\(profile.totalPlays) partidas · \(profile.totalLosses) derrotas")
                    .font(Arcade.font(10))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            VStack(spacing: 4) {
                Text("\(profile.totalWins)")
                    .font(Theme.titleFont(28))
                    .foregroundStyle(profile.color.color)
                Text("victorias")
                    .font(Arcade.font(10))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(14)
        .arcadeFrame(rank == 1 ? Arcade.yellow : Arcade.blue)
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
                ArcadeEmptyState(title: "Jugador eliminado", message: "Este perfil ya no existe.")
            }
        }
        .background(AppBackground())
    }

    private func content(_ profile: Profile) -> some View {
        VStack(spacing: 0) {
            ArcadeHeader(title: profile.name, onBack: { dismiss() }) {
                ArcadeIconButton(symbol: "pencil", name: "Editar", color: Arcade.cyan) { showEditor = true }
            }
            details(profile)
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            ProfileEditorView(profile: profile) { _ in }
        }
        .arcadeDialog(
            "¿Eliminar a \(profile.name)?", isPresented: $confirmDelete,
            message: "Se borran su perfil y sus estadísticas. El historial de partidas se conserva.", confirm: "Eliminar"
        ) {
            store.deleteProfile(profile.id)
            dismiss()
        }
        .arcadeDialog(
            "¿Reiniciar las estadísticas de \(profile.name)?", isPresented: $confirmReset, confirm: "Reiniciar"
        ) { store.resetStats(for: profile.id) }
    }

    private func details(_ profile: Profile) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 10) {
                    PlayerAvatar(profile: profile, size: 96)
                    HStack(spacing: 22) {
                        stat("\(profile.totalWins)", "victorias", profile.color.color)
                        stat("\(profile.totalLosses)", "derrotas", .white)
                        stat("\(profile.totalDraws)", "empates", .white)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Por juego").font(Arcade.font(20)).foregroundStyle(Arcade.yellow)
                    ForEach(GameRegistry.all) { game in
                        let s = profile.stats(for: game.id)
                        HStack {
                            GameIcon(definition: game).frame(width: 28, height: 28)
                            Text(game.title).foregroundStyle(.white)
                            Spacer()
                            if game.mode == .solo {
                                Text(s.bestScore.map { "Récord \($0)" } ?? "—")
                                    .foregroundStyle(Theme.secondaryText)
                            } else {
                                Text("\(s.wins) G · \(s.losses) P · \(s.draws) E")
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                        .font(Arcade.font(13))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    }
                }
                .padding(16)
                .cardStyle()

                let rivals = store.profiles.filter { $0.id != profile.id }
                if !rivals.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Cara a cara").font(Arcade.font(20)).foregroundStyle(Arcade.yellow)
                        ForEach(rivals) { rival in
                            let h = store.headToHead(profile.id, rival.id)
                            HStack {
                                PlayerAvatar(profile: rival, size: 28)
                                Text("vs \(rival.name)").foregroundStyle(.white)
                                Spacer()
                                Text("\(h.aWins) – \(h.bWins)")
                                    .foregroundStyle(h.aWins >= h.bWins ? profile.color.color : rival.color.color)
                            }
                            .font(Arcade.font(15))
                        }
                    }
                    .padding(16)
                    .cardStyle()
                }

                VStack(spacing: 10) {
                    Button("Reiniciar estadísticas") { confirmReset = true }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("Eliminar jugador") { confirmDelete = true }
                        .buttonStyle(SecondaryButtonStyle(color: Arcade.red))
                }
            }
            .padding(16)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    private func stat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 5) {
            Text(value).font(Theme.titleFont(26)).foregroundStyle(color)
            Text(label).font(Arcade.font(10)).foregroundStyle(Theme.secondaryText)
        }
    }
}
