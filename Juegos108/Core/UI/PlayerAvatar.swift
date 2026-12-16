import SwiftUI

/// Círculo con el color del jugador y su emoji o inicial.
struct PlayerAvatar: View {
    let name: String
    let color: Color
    var emoji: String = ""
    var isBot: Bool = false
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [color.opacity(0.95), color.opacity(0.55)],
                        center: .topLeading, startRadius: 2, endRadius: size
                    )
                )
            Circle().strokeBorder(.white.opacity(0.35), lineWidth: max(1, size / 30))
            if isBot {
                Image(systemName: "cpu")
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(.white)
            } else if !emoji.isEmpty {
                Text(emoji).font(.system(size: size * 0.52))
            } else {
                Text(initial)
                    .font(.system(size: size * 0.45, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(0.5), radius: size / 6)
        .accessibilityHidden(true)
    }

    private var initial: String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?"
    }
}

extension PlayerAvatar {
    init(player: Player, size: CGFloat = 44) {
        self.init(name: player.name, color: player.color, emoji: player.emoji, isBot: player.isBot, size: size)
    }

    init(profile: Profile, size: CGFloat = 44) {
        self.init(name: profile.name, color: profile.color.color, emoji: profile.emoji, isBot: false, size: size)
    }
}
