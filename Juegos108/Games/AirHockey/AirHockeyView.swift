import SwiftUI

struct AirHockeyView: View {
    let session: GameSession
    @State private var engine: AirHockeyEngine

    init(session: GameSession) {
        self.session = session
        _engine = State(initialValue: AirHockeyEngine(players: session.players, firstServeTo: session.startingPlayerIndex))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !session.isRunning)) { timeline in
            ZStack {
                Canvas { ctx, size in
                    engine.step(now: timeline.date, size: size)
                    engine.draw(ctx, size: size, now: timeline.date)
                }
                .pixelated(4)
                Canvas { [date = timeline.date] ctx, size in
                    engine.drawText(ctx, size: size, now: date)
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
                    guard await session.wait(.milliseconds(800)) else { return }
                    session.finish(winner: winner, scores: scores)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Mesa de air hockey")
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: AirHockeyModule.definition, players: players, store: nil))
}
