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
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    PlayerAvatar(name: trimmedName.isEmpty ? "?" : trimmedName, color: color.color, emoji: emoji, size: 110)
                        .animation(.spring(duration: 0.3), value: color)
                        .padding(.top, 8)

                    TextField("Nombre", text: $name)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .multilineTextAlignment(.center)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($nameFocused)
                        .padding(14)
                        .cardStyle(cornerRadius: 16)
                        .submitLabel(.done)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Color").font(.headline).foregroundStyle(.white)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 12)], spacing: 12) {
                            ForEach(PlayerColor.allCases) { option in
                                Button {
                                    Haptics.selection()
                                    color = option
                                } label: {
                                    Circle()
                                        .fill(option.color)
                                        .frame(width: 44, height: 44)
                                        .overlay(
                                            Circle().strokeBorder(.white, lineWidth: color == option ? 3 : 0)
                                        )
                                        .overlay {
                                            if takenColors.contains(option) && color != option {
                                                Image(systemName: "person.fill")
                                                    .font(.caption)
                                                    .foregroundStyle(.black.opacity(0.4))
                                            }
                                        }
                                }
                                .accessibilityLabel(option.name)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Emoji (opcional)").font(.headline).foregroundStyle(.white)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 10)], spacing: 10) {
                            ForEach(Self.emojis, id: \.self) { option in
                                Button {
                                    Haptics.selection()
                                    emoji = option
                                } label: {
                                    Group {
                                        if option.isEmpty {
                                            Text("Aa").font(.headline).foregroundStyle(.white)
                                        } else {
                                            Text(option).font(.title2)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                                    .background(
                                        Circle().fill(emoji == option ? color.color.opacity(0.4) : Color.white.opacity(0.06))
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(AppBackground())
            .navigationTitle(profile == nil ? "Nuevo jugador" : "Editar jugador")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", systemImage: "xmark") {
                        onFinish(nil)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", systemImage: "checkmark") { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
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
        }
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
