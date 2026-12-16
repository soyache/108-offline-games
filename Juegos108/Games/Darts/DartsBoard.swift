import CoreGraphics
import Foundation

/// Geometría de una diana reglamentaria, en coordenadas normalizadas:
/// (0, 0) = centro, y hacia abajo, radio 1 = borde exterior del anillo doble.
enum DartsBoard {
    /// Números en sentido horario empezando arriba.
    static let numbers = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]

    // Radios reglamentarios (mm) / 170 mm
    static let bullRadius: CGFloat = 6.35 / 170
    static let outerBullRadius: CGFloat = 15.9 / 170
    static let tripleInner: CGFloat = 99 / 170
    static let tripleOuter: CGFloat = 107 / 170
    static let doubleInner: CGFloat = 162 / 170

    // Radios "de apuntar" (centro de cada anillo)
    static let aimSingle: CGFloat = (107 + 162) / 2 / 170
    static let aimTriple: CGFloat = 103 / 170
    static let aimDouble: CGFloat = 166 / 170

    struct Hit: Equatable {
        let base: Int
        let multiplier: Int

        var points: Int { base * multiplier }

        var label: String {
            if base == 0 { return "Fuera" }
            if base == 25 { return multiplier == 2 ? "Bull" : "25" }
            switch multiplier {
            case 3: return "T\(base)"
            case 2: return "D\(base)"
            default: return "\(base)"
            }
        }

        static let miss = Hit(base: 0, multiplier: 0)
    }

    static func score(at p: CGPoint) -> Hit {
        let r = hypot(p.x, p.y)
        if r <= bullRadius { return Hit(base: 25, multiplier: 2) }
        if r <= outerBullRadius { return Hit(base: 25, multiplier: 1) }
        if r > 1 { return .miss }
        var degrees = atan2(Double(p.x), Double(-p.y)) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        let index = Int((degrees + 9).truncatingRemainder(dividingBy: 360) / 18) % 20
        let base = numbers[index]
        let multiplier: Int
        if r >= tripleInner && r <= tripleOuter {
            multiplier = 3
        } else if r >= doubleInner {
            multiplier = 2
        } else {
            multiplier = 1
        }
        return Hit(base: base, multiplier: multiplier)
    }

    /// Ángulo (grados, horario desde arriba) del centro del segmento de `number`.
    static func angle(of number: Int) -> Double {
        Double(numbers.firstIndex(of: number) ?? 0) * 18
    }

    /// Punto normalizado en el segmento `number` a distancia `radius` del centro.
    static func point(number: Int, radius: CGFloat) -> CGPoint {
        let a = angle(of: number) * .pi / 180
        return CGPoint(x: radius * CGFloat(sin(a)), y: -radius * CGFloat(cos(a)))
    }

    /// Punto en el círculo (ángulo horario desde arriba, en grados).
    static func polar(_ degrees: Double, _ radius: CGFloat) -> CGPoint {
        let a = degrees * .pi / 180
        return CGPoint(x: radius * CGFloat(sin(a)), y: -radius * CGFloat(cos(a)))
    }
}

/// Estrategia de la computadora en 301.
enum DartsAI {
    /// Punto normalizado al que apunta el bot según lo que le falta.
    static func target(remaining: Int, difficulty: BotDifficulty) -> CGPoint {
        if remaining == 50 { return .zero }
        if remaining == 25 { return DartsBoard.point(number: 20, radius: DartsBoard.outerBullRadius * 0.7) }
        if remaining <= 20 { return DartsBoard.point(number: remaining, radius: DartsBoard.aimSingle) }
        if remaining <= 40, remaining % 2 == 0, difficulty != .easy {
            return DartsBoard.point(number: remaining / 2, radius: DartsBoard.aimDouble)
        }
        if remaining <= 60, remaining % 3 == 0, difficulty == .hard {
            return DartsBoard.point(number: remaining / 3, radius: DartsBoard.aimTriple)
        }
        if remaining <= 40 {
            // Deja un número cerrable con un sencillo.
            return DartsBoard.point(number: min(20, remaining - 1), radius: DartsBoard.aimSingle)
        }
        if remaining < 60, difficulty != .easy {
            // El triple 20 se pasaría: deja 40 para cerrar con el doble 20.
            return DartsBoard.point(number: remaining - 40, radius: DartsBoard.aimSingle)
        }
        switch difficulty {
        case .hard, .medium:
            return DartsBoard.point(number: 20, radius: DartsBoard.aimTriple)
        case .easy:
            return DartsBoard.point(number: 20, radius: DartsBoard.aimSingle)
        }
    }

    /// Desviación típica del tiro (en radios normalizados).
    static func spread(_ difficulty: BotDifficulty) -> CGFloat {
        switch difficulty {
        case .easy: 0.17
        case .medium: 0.09
        case .hard: 0.045
        }
    }

    /// Normal(0, sigma) con Box–Muller.
    static func gaussian(_ sigma: CGFloat) -> CGFloat {
        let u1 = Double.random(in: Double.ulpOfOne..<1)
        let u2 = Double.random(in: 0..<1)
        return CGFloat(sqrt(-2 * log(u1)) * cos(2 * .pi * u2)) * sigma
    }

    static func scatter(_ p: CGPoint, sigma: CGFloat) -> CGPoint {
        CGPoint(x: p.x + gaussian(sigma), y: p.y + gaussian(sigma))
    }
}
