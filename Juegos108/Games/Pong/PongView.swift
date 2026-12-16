import SwiftUI

struct PongView: View {
    let session: GameSession
    @State private var engine: PongEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: PongEngine(players: session.players, firstServeToward: session.startingPlayerIndex))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !session.isRunning)) { timeline in
            ZStack {
                Canvas { ctx, size in
                    engine.step(now: timeline.date, size: size)
                    engine.draw(ctx, size: size)
                }
                .pixelated(4)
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
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .onAppear {
            engine.onGameOver = { [session] winner, scores in
                Task {
                    guard await session.wait(.milliseconds(700)) else { return }
                    session.finish(winner: winner, scores: scores)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Cancha de ping pong")
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.medium))]
    return GameHostView(session: GameSession(definition: PongModule.definition, players: players, store: nil))
}
