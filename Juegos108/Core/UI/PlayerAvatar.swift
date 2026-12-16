import SwiftUI

/// Muñeco de píxeles del color del jugador; si eligió un emoji, el emoji dentro de su marco.
struct PlayerAvatar: View {
    let name: String
    let color: Color
    var emoji: String = ""
    var isBot: Bool = false
    var size: CGFloat = 44

    private static let person = [
        "...PPPPPP...",
        "..PPPPPPPP..",
        ".PPPPPPPPPP.",
        "PPPPPPPPPPPP",
        "PPWWPPPPWWPP",
        "PPWKPPPPWKPP",
        "PPPPPPPPPPPP",
        "PPPKPPPPKPPP",
        "PPPPKKKKPPPP",
        ".PPPPPPPPPP.",
        "..PPPPPPPP..",
        "...PPPPPP...",
    ]
    private static let robot = [
        ".....PP.....",
        ".....PP.....",
        ".PPPPPPPPPP.",
        ".PPPPPPPPPP.",
        "PPKKKPPKKKPP",
        "PPKWKPPKWKPP",
        "PPKKKPPKKKPP",
        ".PPPPPPPPPP.",
        ".PPKPKPKPPP.",
        ".PPPPPPPPPP.",
        "...PP..PP...",
        "..PPP..PPP..",
    ]

    var body: some View {
        Group {
            if isBot {
                PixelSprite(rows: Self.robot, tint: color)
            } else if !emoji.isEmpty {
                PixelEmoji(emoji: emoji)
                    .padding(size * 0.14)
                    .frame(width: size, height: size)
                    .arcadeFrame(color, lineWidth: max(2, (size / 14).rounded()))
            } else {
                PixelSprite(rows: Self.person, tint: color)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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
