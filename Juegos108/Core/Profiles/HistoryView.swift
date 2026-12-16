import SwiftUI

/// Últimas partidas jugadas en el teléfono.
struct HistoryView: View {
    @Environment(ProfileStore.self) private var store
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Group {
                if store.history.isEmpty {
                    ContentUnavailableView(
                        "Sin partidas todavía",
                        systemImage: "clock",
                        description: Text("Aquí aparecerá cada duelo con su ganador.")
                    )
                } else {
                    List {
                        ForEach(store.history.prefix(300)) { match in
                            HistoryRow(match: match)
                                .listRowBackground(Color.white.opacity(0.05))
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(AppBackground())
            .navigationTitle("Historial")
            .toolbar {
                if !store.history.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Borrar historial", systemImage: "trash") { confirmClear = true }
                    }
                }
            }
            .confirmationDialog("¿Borrar todo el historial?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Borrar", role: .destructive) { store.clearHistory() }
            } message: {
                Text("Las victorias de cada jugador se conservan.")
            }
        }
    }
}

struct HistoryRow: View {
    let match: MatchRecord

    private var game: GameDefinition? { GameRegistry.definition(id: match.gameID) }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: game?.symbol ?? "gamecontroller")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(
                    LinearGradient(colors: game?.colors ?? [.gray, .gray], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
            VStack(alignment: .leading, spacing: 2) {
                summary
                    .font(.subheadline.weight(.semibold))
                Text("\(game?.title ?? match.gameID) · \(match.date.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.vertical, 4)
    }

    private var summary: Text {
        let names = match.names
        func colored(_ i: Int) -> Text {
            Text(names.indices.contains(i) ? names[i] : "?")
                .foregroundColor(match.colors.indices.contains(i) ? match.colors[i].color : .white)
                .bold()
        }
        if names.count == 1 {
            let score = match.scores?.first.map { "\($0) puntos" } ?? ""
            return colored(0) + Text(" · \(score)").foregroundColor(.white)
        }
        guard names.count >= 2 else { return Text("—") }
        if let w = match.winnerIndex {
            let loser = w == 0 ? 1 : 0
            var text = colored(w) + Text(" venció a ").foregroundColor(.white) + colored(loser)
            if let scores = match.scores, scores.count == 2 {
                text = text + Text("  \(scores[w])–\(scores[loser])").foregroundColor(Theme.secondaryText)
            }
            return text
        }
        return colored(0) + Text(" empató con ").foregroundColor(.white) + colored(1)
    }
}
