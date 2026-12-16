import SwiftUI

struct LightCyclesView: View {
    let session: GameSession
    @State private var game: LightCyclesGame

    init(session: GameSession) {
        self.session = session
        _game = State(initialValue: LightCyclesGame(players: session.players))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !session.isRunning)) { timeline in
            ZStack {
                Canvas { ctx, size in
                    game.step(now: timeline.date, size: size)
                    game.draw(ctx, size: size, now: timeline.date)
                }
                .pixelated(4)
                Canvas { [date = timeline.date] ctx, size in
                    game.drawText(ctx, size: size, now: date)
                }
            }
        }
        .overlay {
            MultiTouchSurface { touches in
                game.touchesChanged(touches)
            }
        }
        .padding(8)
        .onAppear {
            game.onGameOver = { [session] winner, points in
                Task {
                    guard await session.wait(.milliseconds(1200)) else { return }
                    session.finish(winner: winner, scores: points)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Arena de motos de luz")
    }
}

#Preview {
    let store = ProfileStore.preview()
    let players = [store.resolve(.profile(store.profiles[0].id)), store.resolve(.bot(.hard))]
    return GameHostView(session: GameSession(definition: LightCyclesModule.definition, players: players, store: nil))
}
