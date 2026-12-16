import SwiftUI

/// Pantalla principal: todos los juegos en tarjetas.
struct CatalogView: View {
    @Environment(ProfileStore.self) private var store
    @State private var path: [String] = []
    @State private var activeSession: GameSession?

    private let columns = [GridItem(.adaptive(minimum: 158, maximum: 260), spacing: 14)]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    hero
                    section(.duel, games: GameRegistry.duels)
                    if GameRegistry.solo.isEmpty {
                        comingSoon
                    } else {
                        section(.solo, games: GameRegistry.solo)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("108 Juegos")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(for: String.self) { gameID in
                if let definition = GameRegistry.definition(id: gameID) {
                    MatchSetupView(definition: definition) { session in
                        activeSession = session
                    }
                }
            }
        }
        .fullScreenCover(item: $activeSession) { session in
            GameHostView(session: session)
                .environment(store)
        }
    }

    private var hero: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("¿Quién gana hoy?")
                    .font(Theme.titleFont(26))
                    .foregroundStyle(.white)
                Text("\(GameRegistry.all.count) juegos offline · \(store.profiles.count) jugadores")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            HStack(spacing: -10) {
                ForEach(store.profiles.prefix(4)) { profile in
                    PlayerAvatar(profile: profile, size: 36)
                }
            }
        }
        .padding(.top, 8)
    }

    private func section(_ mode: GameMode, games: [GameDefinition]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(mode.title)
                .font(.system(.title2, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(games) { game in
                    Button {
                        Haptics.tap()
                        path.append(game.id)
                    } label: {
                        GameCard(definition: game)
                    }
                    .buttonStyle(CardPressStyle())
                }
            }
        }
    }

    private var comingSoon: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(GameMode.solo.title)
                .font(.system(.title2, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
            Label("Muy pronto: bloques, laberintos, naves, ladrillos y más clásicos.", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle()
        }
    }
}

/// Tarjeta de un juego en el catálogo.
struct GameCard: View {
    let definition: GameDefinition

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: definition.symbol)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                Spacer()
                if definition.supportsBots {
                    Image(systemName: "cpu")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(6)
                        .background(.black.opacity(0.2), in: Circle())
                        .accessibilityLabel("Se puede jugar contra la computadora")
                }
            }
            Spacer(minLength: 8)
            Text(definition.title)
                .font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(definition.tagline)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2, reservesSpace: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
        .background(
            LinearGradient(colors: definition.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: (definition.colors.first ?? .clear).opacity(0.35), radius: 12, y: 6)
    }
}

struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

#Preview {
    CatalogView()
        .environment(ProfileStore.preview())
        .preferredColorScheme(.dark)
}
