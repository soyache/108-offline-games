import SwiftUI

/// Dibujo de píxeles escrito con letras: una cadena por fila, una letra por píxel.
///
/// `.` transparente · `W` blanco · `R` rojo · `Y` amarillo · `B` azul · `C` cian · `G` verde ·
/// `O` naranja · `M` magenta · `A` gris · `K` negro · `D` rojo oscuro · `S` gris oscuro · `P` el color `tint` (por ejemplo el del jugador).
struct PixelSprite: View {
    let rows: [String]
    var tint: Color = .white

    var body: some View {
        Image(uiImage: PixelSpriteCache.image(rows: rows, tint: tint))
            .interpolation(.none)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .accessibilityHidden(true)
    }
}

@MainActor
enum PixelSpriteCache {
    private struct Key: Hashable {
        let rows: [String]
        let tint: UIColor
    }
    private static var images: [Key: UIImage] = [:]

    private static let palette: [Character: UInt32] = [
        "W": 0xFFFFFF, "R": 0xFF2E4D, "Y": 0xFFE100, "B": 0x2038FF, "C": 0x22E0FF,
        "G": 0x00C853, "O": 0xFF9D00, "M": 0xFF3DD8, "A": 0x8A8FA8, "K": 0x000000,
        "D": 0x7A0018, "S": 0x33364A,
    ]

    static func image(rows: [String], tint: Color) -> UIImage {
        let key = Key(rows: rows, tint: UIColor(tint))
        if let hit = images[key] { return hit }
        let size = CGSize(width: rows.map(\.count).max() ?? 1, height: max(1, rows.count))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            for (y, row) in rows.enumerated() {
                for (x, letter) in row.enumerated() {
                    if letter == "P" {
                        key.tint.setFill()
                    } else if let hex = palette[letter] {
                        UIColor(Color(hex: hex)).setFill()
                    } else {
                        continue
                    }
                    ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        images[key] = image
        return image
    }
}

/// Emoji convertido a píxeles, para que combine con el resto.
struct PixelEmoji: View {
    let emoji: String

    var body: some View {
        Image(uiImage: PixelEmojiCache.image(emoji))
            .interpolation(.none)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

@MainActor
private enum PixelEmojiCache {
    private static var images: [String: UIImage] = [:]

    static func image(_ emoji: String) -> UIImage {
        if let hit = images[emoji] { return hit }
        let side: CGFloat = 18
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let text = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 15)])
            let box = text.size()
            text.draw(at: CGPoint(x: (side - box.width) / 2, y: (side - box.height) / 2))
        }
        images[emoji] = image
        return image
    }
}

/// Dibujo de un juego para el catálogo y el historial. Si el juego no tiene, usa su símbolo.
struct GameIcon: View {
    let definition: GameDefinition?

    var body: some View {
        if let rows = definition?.sprite ?? definition.flatMap({ GameSprites.all[$0.id] }) {
            PixelSprite(rows: rows)
        } else {
            GeometryReader { proxy in
                ArcadeSymbol(systemName: definition?.symbol ?? "gamecontroller.fill")
                    .font(.system(size: proxy.size.width * 0.6, weight: .black))
                    .foregroundStyle(Arcade.cyan)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .aspectRatio(1, contentMode: .fit)
        }
    }
}

/// SF Symbol convertido a píxeles gordos. Se usa igual que `Image(systemName:)`:
/// respeta `.font` (tamaño) y `.foregroundStyle` (color).
struct ArcadeSymbol: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .opacity(0)
            .overlay {
                GeometryReader { proxy in
                    if proxy.size.width > 1, proxy.size.height > 1 {
                        Image(uiImage: ArcadeSymbolCache.image(systemName, size: proxy.size))
                            .renderingMode(.template)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    }
                }
            }
    }
}

@MainActor
private enum ArcadeSymbolCache {
    private static var images: [String: UIImage] = [:]

    static func image(_ name: String, size: CGSize) -> UIImage {
        // Entre 10 y 16 píxeles de alto: suficiente para reconocer la figura.
        let block = max(1, (max(size.width, size.height) / 14).rounded())
        let w = max(4, Int((size.width / block).rounded())), h = max(4, Int((size.height / block).rounded()))
        let key = "\(name)-\(w)x\(h)"
        if let hit = images[key] { return hit }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let symbol = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 60, weight: .black))?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        let result: UIImage? = bytes.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ), let symbol else { return nil }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(ctx)
            symbol.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            UIGraphicsPopContext()
            // Sin medios tonos: cada píxel está prendido o apagado.
            for i in stride(from: 0, to: w * h * 4, by: 4) {
                let on: UInt8 = raw[i + 3] > 110 ? 255 : 0
                for k in 0..<4 { raw[i + k] = on }
            }
            return ctx.makeImage().map { UIImage(cgImage: $0) }
        }
        let image = result ?? UIImage()
        images[key] = image
        return image
    }
}
