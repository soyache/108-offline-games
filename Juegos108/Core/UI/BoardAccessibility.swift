import SwiftUI

extension View {
    /// Hace que un tablero dibujado se pueda jugar con VoiceOver: una casilla por elemento,
    /// con su descripción y la misma acción que al tocarla.
    func boardAccessibility(
        _ name: String, rows: Int, columns: Int,
        label: @escaping (Int) -> String, action: @escaping (Int) -> Void
    ) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityChildren {
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<columns, id: \.self) { col in
                                let index = row * columns + col
                                Rectangle()
                                    .accessibilityElement()
                                    .accessibilityLabel("Fila \(row + 1), columna \(col + 1): \(label(index))")
                                    .accessibilityAddTraits(.isButton)
                                    .accessibilityAction { action(index) }
                            }
                        }
                    }
                }
            }
    }
}
