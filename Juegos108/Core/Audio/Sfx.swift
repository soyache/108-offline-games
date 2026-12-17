import Foundation

/// Todos los efectos de sonido de la app. Son recetas originales: notas, no archivos.
/// Para uno nuevo agrega un caso y sus notas; se pre-calcula solo.
enum Sfx: String, CaseIterable {
    // Menús
    case toque, seleccion, empezar, error
    // Tableros y cartas
    case ficha, captura, corona, voltear, carta, par, trazo, caja, bandera, revelar, combinar, fichas, veintiuno
    // Canchas
    case rebote, pared, gol, silbato, patada, atajada, dardo, diana
    // Batallas
    case disparo, canon, impacto, explosion, explosionGrande, agua
    // Arcade
    case salto, giro, caida, linea, cuadruple, comer, moneda, poder, rozon, choque, nivel, platillo
    // Momentos
    case cuenta, salida, victoria, derrota, empate, record, finSolo

    var notes: [ChipNote] {
        switch self {
        case .toque: return [sq(660, 880, 0, 0.05, 0.28)]
        case .seleccion: return [sq(990, 990, 0, 0.025, 0.2, duty: 0.25)]
        case .empezar: return arpegio([67, 71, 74, 79], step: 0.055, length: 0.11, 0.3)
        case .error: return [sq(150, 110, 0, 0.09, 0.35), sq(150, 95, 0.1, 0.13, 0.35)]

        case .ficha: return [tri(330, 150, 0, 0.09, 0.8), noise(2600, 900, 0, 0.03, 0.3)]
        case .captura: return [noise(3200, 500, 0, 0.12, 0.45), sq(520, 130, 0.02, 0.16, 0.32), tri(160, 70, 0.04, 0.14, 0.6)]
        case .corona: return arpegio([72, 76, 79, 84], step: 0.06, length: 0.14, 0.3, duty: 0.25)
        case .voltear: return [noise(5200, 2400, 0, 0.035, 0.32), sq(740, 1100, 0.02, 0.04, 0.16, duty: 0.25)]
        case .carta: return [noise(3800, 1300, 0, 0.045, 0.4), tri(260, 180, 0.01, 0.05, 0.5)]
        case .par: return [sq(n(76), n(76), 0, 0.08, 0.3, duty: 0.25), sq(n(83), n(83), 0.08, 0.18, 0.3, duty: 0.25)]
        case .trazo: return [noise(6000, 3400, 0, 0.05, 0.26), sq(440, 560, 0, 0.05, 0.2)]
        case .caja: return arpegio([72, 79, 84], step: 0.05, length: 0.1, 0.3)
        case .bandera: return [sq(520, 780, 0, 0.06, 0.28), sq(780, 780, 0.06, 0.05, 0.22)]
        case .revelar: return [tri(420, 620, 0, 0.05, 0.6)]
        case .combinar: return [sq(300, 600, 0, 0.09, 0.3), tri(150, 300, 0, 0.1, 0.5)]
        // Fichas de casino que chocan: dos clics secos y un tintineo.
        case .fichas: return [noise(7000, 5000, 0, 0.025, 0.36), noise(6400, 4200, 0.05, 0.025, 0.3), sq(1480, 1480, 0.05, 0.06, 0.14, duty: 0.25)]
        // Blackjack: escalera rápida que termina en un acorde largo.
        case .veintiuno: return arpegio([64, 69, 73, 76, 81], step: 0.05, length: 0.09, 0.28, duty: 0.25)
            + [sq(n(85), n(85), 0.25, 0.4, 0.28, hold: 0.5), tri(n(45), n(45), 0.25, 0.4, 0.7)]

        case .rebote: return [sq(480, 480, 0, 0.06, 0.34), tri(240, 200, 0, 0.06, 0.4)]
        case .pared: return [sq(240, 240, 0, 0.045, 0.28)]
        case .gol: return [sq(330, 990, 0, 0.22, 0.32), noise(2500, 5000, 0, 0.22, 0.18)]
            + arpegio([76, 79, 84, 88], step: 0.07, length: 0.15, 0.32, at: 0.22)
        case .silbato: return [sq(2090, 2130, 0, 0.09, 0.2), sq(2130, 2060, 0.11, 0.26, 0.2)]
        case .patada: return [tri(220, 55, 0, 0.12, 0.95), noise(1600, 300, 0, 0.05, 0.4)]
        case .atajada: return [noise(1800, 500, 0, 0.1, 0.5), sq(392, 262, 0.08, 0.16, 0.28)]
        case .dardo: return [noise(4200, 4200, 0, 0.02, 0.3), tri(190, 90, 0.02, 0.09, 0.95)]
        case .diana: return [tri(190, 90, 0, 0.08, 0.9)] + arpegio([79, 83, 86, 91], step: 0.05, length: 0.1, 0.28, at: 0.05)

        case .disparo: return [sq(1250, 260, 0, 0.11, 0.24, duty: 0.25)]
        case .canon: return [noise(1400, 180, 0, 0.28, 0.6), tri(190, 45, 0, 0.26, 0.95)]
        case .impacto: return [noise(2800, 700, 0, 0.09, 0.45), sq(300, 120, 0, 0.08, 0.26)]
        case .explosion: return [noise(2400, 160, 0, 0.36, 0.62), tri(140, 40, 0, 0.26, 0.8)]
        case .explosionGrande: return [noise(3000, 80, 0, 0.75, 0.72, hold: 0.25), tri(170, 30, 0, 0.5, 0.9), noise(700, 60, 0.12, 0.6, 0.5)]
        case .agua: return [noise(900, 5200, 0, 0.1, 0.24), noise(5200, 1200, 0.1, 0.2, 0.22)]

        case .salto: return [sq(300, 720, 0, 0.1, 0.26)]
        case .giro: return [sq(560, 700, 0, 0.04, 0.22, duty: 0.25)]
        case .caida: return [tri(210, 65, 0, 0.1, 0.95), noise(1200, 300, 0, 0.05, 0.32)]
        case .linea: return arpegio([69, 73, 76, 81], step: 0.045, length: 0.1, 0.3) + [noise(5000, 1200, 0, 0.22, 0.18)]
        case .cuadruple: return arpegio([69, 73, 76, 81, 85, 88, 93], step: 0.05, length: 0.13, 0.32) + [noise(6000, 500, 0, 0.45, 0.25)]
        case .comer: return [sq(380, 760, 0, 0.045, 0.28), sq(760, 420, 0.045, 0.045, 0.24)]
        case .moneda: return [sq(n(88), n(88), 0, 0.04, 0.24, duty: 0.25), sq(n(91), n(91), 0.04, 0.04, 0.24, duty: 0.25), sq(n(96), n(96), 0.08, 0.15, 0.24, duty: 0.25)]
        case .poder: return arpegio([60, 64, 67, 72, 76, 79, 84], step: 0.038, length: 0.07, 0.3, duty: 0.25)
        case .rozon: return [noise(1600, 6500, 0, 0.16, 0.28), sq(620, 1240, 0.03, 0.1, 0.18, duty: 0.25)]
        case .choque: return [noise(3400, 110, 0, 0.5, 0.7, hold: 0.3), sq(180, 48, 0, 0.35, 0.32), tri(120, 35, 0.02, 0.4, 0.8)]
        case .nivel: return arpegio([67, 72, 76, 79, 76, 79, 84], step: 0.075, length: 0.14, 0.3)
        case .platillo: return [sq(880, 1320, 0, 0.1, 0.2, duty: 0.25), sq(1320, 880, 0.1, 0.1, 0.2, duty: 0.25), sq(880, 1760, 0.2, 0.16, 0.2, duty: 0.25)]

        case .cuenta: return [sq(440, 440, 0, 0.1, 0.3, hold: 0.7)]
        case .salida: return [sq(880, 880, 0, 0.3, 0.3, hold: 0.6)]
        case .victoria:
            // Fanfarria original en sol mayor con bajo de triángulo.
            return arpegio([67, 71, 74], step: 0.1, length: 0.12, 0.3)
                + [sq(n(79), n(79), 0.3, 0.22, 0.32, hold: 0.6), sq(n(76), n(76), 0.52, 0.1, 0.3), sq(n(79), n(79), 0.62, 0.1, 0.3),
                   sq(n(83), n(83), 0.72, 0.5, 0.32, hold: 0.5), sq(n(74), n(74), 0.72, 0.5, 0.2, duty: 0.25, hold: 0.5),
                   tri(n(43), n(43), 0, 0.28, 0.7), tri(n(48), n(48), 0.3, 0.4, 0.7), tri(n(43), n(43), 0.72, 0.5, 0.8)]
        case .derrota:
            return [sq(n(67), n(66), 0, 0.2, 0.3, hold: 0.6), sq(n(63), n(62), 0.2, 0.2, 0.3, hold: 0.6), sq(n(60), n(59), 0.4, 0.2, 0.3, hold: 0.6),
                    sq(n(55), n(48), 0.6, 0.5, 0.32, hold: 0.3), tri(n(43), n(36), 0.6, 0.5, 0.7)]
        case .empate: return [sq(n(72), n(72), 0, 0.14, 0.28, hold: 0.6), sq(n(69), n(69), 0.16, 0.14, 0.28, hold: 0.6), sq(n(72), n(72), 0.32, 0.26, 0.28, hold: 0.4)]
        case .record:
            return arpegio([72, 76, 79, 84, 79, 84, 88, 91], step: 0.08, length: 0.14, 0.3, duty: 0.25)
                + [sq(n(96), n(96), 0.64, 0.45, 0.3, hold: 0.5), tri(n(48), n(48), 0, 0.3, 0.7), tri(n(55), n(55), 0.32, 0.3, 0.7), tri(n(48), n(48), 0.64, 0.45, 0.8)]
        case .finSolo: return [sq(n(72), n(72), 0, 0.1, 0.28), sq(n(76), n(76), 0.1, 0.1, 0.28), sq(n(79), n(79), 0.2, 0.26, 0.28, hold: 0.4)]
        }
    }
}

// MARK: - Ayudas para escribir recetas

/// Frecuencia de una nota MIDI (69 = la de 440 Hz).
private func n(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

private func sq(_ from: Double, _ to: Double, _ start: Double, _ length: Double, _ volume: Float, duty: Float = 0.5, hold: Double = 0.2) -> ChipNote {
    ChipNote(wave: .square(duty: duty), from: from, to: to, start: start, length: length, volume: volume, hold: hold)
}

private func tri(_ from: Double, _ to: Double, _ start: Double, _ length: Double, _ volume: Float) -> ChipNote {
    ChipNote(wave: .triangle, from: from, to: to, start: start, length: length, volume: volume, hold: 0.3)
}

/// El ruido cambia de muestra `from`…`to` veces por segundo (×4 para que llegue a los agudos).
private func noise(_ from: Double, _ to: Double, _ start: Double, _ length: Double, _ volume: Float, hold: Double = 0.1) -> ChipNote {
    ChipNote(wave: .noise, from: from * 4, to: to * 4, start: start, length: length, volume: volume, hold: hold)
}

private func arpegio(_ midi: [Double], step: Double, length: Double, _ volume: Float, duty: Float = 0.5, at start: Double = 0) -> [ChipNote] {
    midi.enumerated().map { sq(n($1), n($1), start + Double($0) * step, length, volume, duty: duty) }
}
