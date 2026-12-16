import SwiftUI

/// Últimas partidas jugadas en el teléfono.
struct HistoryView: View {
    @Environment(ProfileStore.self) private var store
    @State private var confirmClear = false

    private var acciones: [AccionBarra] {
        guard !store.history.isEmpty else { return [] }
        return [AccionBarra(titulo: "Borrar historial", simbolo: "trash.fill", corto: "Borrar", color: Arcade.red) { confirmClear = true }]
    }

    var body: some View {
        NavigationStack {
            contenido
                .barraDeSecciones()
                .conBarraDuo()
        }
    }

    private var contenido: some View {
        VStack(spacing: 0) {
            ArcadeHeader(title: "Tabla", acciones: acciones)
            if store.history.isEmpty {
                ArcadeEmptyState(title: "Sin partidas", message: "Aquí aparecerá cada duelo con su ganador.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(store.history.prefix(300)) { HistoryRow(match: $0) }
                    }
                    .padding(16)
                    .frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(AppBackground())
        .arcadeDialog(
            "¿Borrar todo el historial?", isPresented: $confirmClear,
            message: "También se borra el cara a cara entre jugadores. Las victorias de cada uno se conservan.", confirm: "Borrar"
        ) { store.clearHistory() }
    }
}

struct HistoryRow: View {
    let match: MatchRecord

    private var game: GameDefinition? { GameRegistry.definition(id: match.gameID) }

    var body: some View {
        HStack(spacing: 12) {
            GameIcon(definition: game)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 6) {
                summary
                    .font(Arcade.font(15))
                    .lineSpacing(3)
                Text("\(game?.title ?? match.gameID) · \(match.date.formatted(.relative(presentation: .named)))")
                    .font(Arcade.font(10))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .arcadeFrame(Arcade.blue)
        .accessibilityElement(children: .combine)
    }

    private var summary: Text {
        let names = match.names
        func colored(_ i: Int) -> Text {
            Text(names.indices.contains(i) ? names[i] : "?")
                .foregroundColor(match.colors.indices.contains(i) ? match.colors[i].color : .white)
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
