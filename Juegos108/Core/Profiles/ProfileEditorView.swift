import SwiftUI

/// Crear o editar un jugador: nombre, color y emoji.
struct ProfileEditorView: View {
    /// `nil` = crear uno nuevo.
    let profile: Profile?
    /// Se llama con el perfil guardado (o `nil` si se canceló).
    var onFinish: (Profile?) -> Void

    @Environment(ProfileStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color: PlayerColor = .azul
    @State private var emoji = ""
    @FocusState private var nameFocused: Bool

    private static let emojis = ["", "😎", "🦊", "🐯", "🐼", "🐸", "🦄", "🐙", "🦖", "👾", "🤖", "👻", "🔥", "⚡️", "⭐️", "🍕", "⚽️", "🎯", "🏓", "👑"]

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            ArcadeHeader(title: profile == nil ? "Nuevo" : "Editar", onBack: {
                onFinish(nil)
                dismiss()
            })
            // Esta hoja no tiene barra del sistema: sus botones van siempre adentro.
            .environment(\.barraLateral, false)
            ScrollView {
                VStack(spacing: 24) {
                    PlayerAvatar(name: trimmedName.isEmpty ? "?" : trimmedName, color: color.color, emoji: emoji, size: 110)
                        .padding(.top, 8)

                    TextField("Nombre", text: $name)
                        .font(Arcade.font(27))
                        .foregroundStyle(color.color)
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($nameFocused)
                        .padding(14)
                        .arcadeFrame(Arcade.cyan)
                        .submitLabel(.done)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Color").font(Arcade.font(17)).foregroundStyle(.white)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 16)], spacing: 16) {
                            ForEach(PlayerColor.allCases) { option in
                                Button {
                                    Haptics.selection()
                                    color = option
                                } label: {
                                    Rectangle()
                                        .fill(option.color)
                                        .frame(width: 44, height: 44)
                                        .overlay(
                                            Rectangle().inset(by: -6).strokeBorder(.white, lineWidth: color == option ? 3 : 0)
                                        )
                                        .overlay {
                                            if takenColors.contains(option) && color != option {
                                                ArcadeSymbol(systemName: "person.fill")
                                                    .foregroundStyle(.black)
                                            }
                                        }
                                }
                                .accessibilityLabel(option.name)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Cara").font(Arcade.font(17)).foregroundStyle(.white)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 10)], spacing: 10) {
                            ForEach(Self.emojis, id: \.self) { option in
                                Button {
                                    Haptics.selection()
                                    emoji = option
                                } label: {
                                    Group {
                                        if option.isEmpty {
                                            PlayerAvatar(name: "", color: color.color, size: 30)
                                        } else {
                                            PixelEmoji(emoji: option).frame(width: 30, height: 30)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                                    .arcadeFrame(emoji == option ? .white : Arcade.darkGray)
                                    .contentShape(Rectangle())
                                }
                                .accessibilityLabel(option.isEmpty ? "Muñeco" : option)
                                .accessibilityAddTraits(emoji == option ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            Button("Guardar") { save() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(trimmedName.isEmpty)
                .opacity(trimmedName.isEmpty ? 0.4 : 1)
                .frame(maxWidth: 420)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
        }
        .background(AppBackground())
        .onAppear {
            if let profile {
                name = profile.name
                color = profile.color
                emoji = profile.emoji
            } else {
                color = store.suggestedColor()
                nameFocused = true
            }
        }
        .scanlines()
        .preferredColorScheme(.dark)
    }

    private var takenColors: Set<PlayerColor> {
        Set(store.profiles.filter { $0.id != profile?.id }.map(\.color))
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        Haptics.success()
        if var existing = profile {
            existing.name = trimmedName
            existing.color = color
            existing.emoji = emoji
            store.updateProfile(existing)
            onFinish(existing)
        } else {
            let created = store.addProfile(name: trimmedName, color: color, emoji: emoji)
            onFinish(created)
        }
        dismiss()
    }
}
