import SwiftUI

/// Ficha redonda de tablero: color plano, borde negro y un brillo de un solo píxel gordo.
/// Va dentro de un tablero con `.pixelated(3)`.
struct ArcadeDisc: View {
    let color: Color
    /// Anillo interior, para fichas con relieve (damas).
    var ring = false
    /// Borde blanco: ficha elegida, última jugada o línea ganadora.
    var highlighted = false

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().fill(highlighted ? .white : .black)
                Circle().inset(by: max(3, side * 0.08)).fill(color)
                if ring {
                    Circle().inset(by: side * 0.2).strokeBorder(.black, lineWidth: max(3, side * 0.06))
                }
                Rectangle().fill(.white)
                    .frame(width: max(3, side * 0.1), height: max(3, side * 0.1))
                    .position(x: side * 0.34, y: side * 0.3)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Tres puntos que se prenden uno tras otro mientras la computadora piensa.
struct ArcadeThinking: View {
    var color: Color = .white

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let step = Int(timeline.date.timeIntervalSinceReferenceDate * 4) % 4
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Rectangle().fill(color).frame(width: 9, height: 9).opacity(i < step ? 1 : 0.2)
                }
            }
        }
        .accessibilityLabel("Pensando")
    }
}

/// Barra para elegir un valor arrastrando (sustituye a `Slider`): tramos que se llenan de color.
struct ArcadeSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var color: Color = Arcade.yellow

    var body: some View {
        GeometryReader { proxy in
            let w = max(1, proxy.size.width)
            let t = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Rectangle().fill(Arcade.darkGray).frame(height: 12)
                Rectangle().fill(color).frame(width: max(0, w * t), height: 12)
                Rectangle().fill(.white).frame(width: 12, height: 28).offset(x: (w - 12) * t)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    let k = min(1, max(0, (drag.location.x - 6) / max(1, w - 12)))
                    value = (range.lowerBound + k * (range.upperBound - range.lowerBound)).rounded()
                }
            )
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityValue("\(Int(value))")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1.0 : -1.0
            value = min(range.upperBound, max(range.lowerBound, value + step))
        }
    }
}
