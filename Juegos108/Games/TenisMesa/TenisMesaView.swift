import SwiftUI

struct TenisMesaView: View {
    let session: GameSession
    @State private var engine: TenisMesaEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: TenisMesaEngine(players: session.players, firstServer: session.startingPlayerIndex))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !session.isRunning)) { timeline in
            ZStack {
                Canvas { ctx, size in
                    engine.step(now: timeline.date, size: size)
                    engine.draw(ctx, size: size)
                }
                .pixelated(3)
                Canvas { [date = timeline.date] ctx, size in
                    _ = date // redibuja en cada cuadro
                    engine.drawText(ctx, size: size)
                }
            }
        }
        .overlay {
            MultiTouchSurface { touches in
                engine.touches = touches
            }
        }
        .padding(8)
        .onAppear {
            engine.onGameOver = { [session] winner, scores in
                Task {
                    guard await session.wait(.milliseconds(900)) else { return }
                    session.finish(winner: winner, scores: scores)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Mesa de tenis de mesa")
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.medium))]
    return GameHostView(session: GameSession(definition: TenisMesaModule.definition, players: players, store: nil))
}
