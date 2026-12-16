import SwiftUI

// MARK: - iPhone Duo: pliegue (fold)
//
// iPhone Duo tiene una pantalla exterior compacta y una interior grande que se dobla.
// Cuando está medio doblado (como libro o como laptop), iOS 27.1+ reporta el pliegue
// como un "reserved region" de tipo `.division`. Ningún control debe quedar sobre él.
//
// Reglas del proyecto (ver CLAUDE.md):
// - Nunca uses `UIScreen.main.bounds`, `userInterfaceIdiom` ni la orientación para el layout.
//   Usa el tamaño del `GeometryReader` del contenedor.
// - Para "tablero + marcador" usa `FoldAwareSplit`: el tablero va de un lado del pliegue
//   y el marcador del otro.
// - Para juegos a pantalla completa lee `proxy.foldFrame` y evita poner controles encima.

extension GeometryProxy {
    /// Marco del pliegue activo en las coordenadas de esta vista, o `nil` si no hay
    /// (teléfono normal, iPhone Duo cerrado o totalmente abierto).
    var foldFrame: CGRect? {
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division).first(where: \.isActive)?.frame
        }
        return nil
    }

    /// Zonas tapadas por hardware (cámara, Dynamic Island) en las coordenadas de esta vista.
    var occludedFrames: [CGRect] {
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .occlusion).map(\.frame)
        }
        return []
    }
}

extension CGRect {
    /// `true` si el pliegue va de arriba a abajo (iPhone Duo doblado como libro).
    var isVerticalFold: Bool { height > width }
}

/// Coloca dos vistas: `primary` (el tablero/juego) y `secondary` (marcador/HUD).
///
/// - Con pliegue activo: cada una de un lado del pliegue (el tablero en la parte que queda
///   apoyada: derecha si es libro, abajo si es laptop).
/// - Sin pliegue y pantalla ancha: marcador a la izquierda, tablero a la derecha.
/// - Sin pliegue y pantalla alta: marcador arriba, tablero abajo.
///
/// Usa un `Layout` propio para que las vistas mantengan su identidad (y su estado)
/// al doblar o desdoblar el teléfono.
struct FoldAwareSplit<Primary: View, Secondary: View>: View {
    var spacing: CGFloat = 16
    /// Fracción máxima del espacio para el marcador cuando no hay pliegue.
    var secondaryFraction: CGFloat = 0.34
    /// Lo mismo, con el marcador arriba (pantalla vertical). Si falta, usa `secondaryFraction`.
    var stackedFraction: CGFloat?
    @ViewBuilder var primary: Primary
    @ViewBuilder var secondary: Secondary

    var body: some View {
        GeometryReader { proxy in
            FoldSplitLayout(fold: proxy.foldFrame, spacing: spacing, secondaryFraction: secondaryFraction, stackedFraction: stackedFraction ?? secondaryFraction) {
                secondary
                primary
            }
            .animation(.linear(duration: 0.14), value: proxy.foldFrame)
        }
    }
}

/// Layout de dos hijos: [secundario, primario].
struct FoldSplitLayout: Layout {
    var fold: CGRect?
    var spacing: CGFloat
    var secondaryFraction: CGFloat
    var stackedFraction: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let local = CGRect(origin: .zero, size: bounds.size)
        guard subviews.count == 2 else {
            for sub in subviews {
                sub.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
            }
            return
        }
        let (secondaryRect, primaryRect) = rects(in: local, secondary: subviews[0])
        place(subviews[0], in: secondaryRect, offset: bounds.origin)
        place(subviews[1], in: primaryRect, offset: bounds.origin)
    }

    private func place(_ sub: LayoutSubview, in rect: CGRect, offset: CGPoint) {
        let size = CGSize(width: max(0, rect.width), height: max(0, rect.height))
        sub.place(
            at: CGPoint(x: offset.x + rect.midX, y: offset.y + rect.midY),
            anchor: .center,
            proposal: ProposedViewSize(size)
        )
    }

    func rects(in r: CGRect, secondary: LayoutSubview) -> (CGRect, CGRect) {
        if let fold, fold.intersects(r) {
            if fold.isVerticalFold {
                let left = CGRect(x: r.minX, y: r.minY, width: fold.minX - r.minX, height: r.height)
                let right = CGRect(x: fold.maxX, y: r.minY, width: r.maxX - fold.maxX, height: r.height)
                return (left, right)
            } else {
                let top = CGRect(x: r.minX, y: r.minY, width: r.width, height: fold.minY - r.minY)
                let bottom = CGRect(x: r.minX, y: fold.maxY, width: r.width, height: r.maxY - fold.maxY)
                return (top, bottom)
            }
        }
        if r.width > r.height * 1.15 {
            let ideal = secondary.sizeThatFits(ProposedViewSize(width: nil, height: r.height)).width
            let w = min(max(ideal, r.width * 0.25), r.width * secondaryFraction)
            let left = CGRect(x: r.minX, y: r.minY, width: w, height: r.height)
            let right = CGRect(x: r.minX + w + spacing, y: r.minY, width: r.width - w - spacing, height: r.height)
            return (left, right)
        } else {
            let ideal = secondary.sizeThatFits(ProposedViewSize(width: r.width, height: nil)).height
            let h = min(ideal, r.height * stackedFraction)
            let top = CGRect(x: r.minX, y: r.minY, width: r.width, height: h)
            let bottom = CGRect(x: r.minX, y: r.minY + h + spacing, width: r.width, height: r.height - h - spacing)
            return (top, bottom)
        }
    }
}
