import Foundation

/// Formas de onda de las consolas de 8 bits.
enum ChipWave: Equatable {
    /// Onda cuadrada; `duty` es el ciclo de trabajo (0,5 redonda, 0,125 nasal).
    case square(duty: Float)
    case triangle
    /// Ruido "de muestra y retención": la frecuencia decide si truena (grave) o chista (agudo).
    case noise
}

/// Una nota: se desliza de `from` a `to` Hz y se apaga sola.
struct ChipNote: Equatable {
    var wave: ChipWave
    var from: Double
    var to: Double
    /// Segundos desde el inicio del efecto.
    var start: Double
    var length: Double
    var volume: Float
    /// Parte de la nota (0…1) que suena pareja antes de empezar a apagarse.
    var hold: Double = 0.2
}

/// Sintetizador de efectos. No usa archivos: calcula cada muestra con las notas de la receta.
enum ChipSynth {
    static let sampleRate = 44_100.0

    static func duration(of notes: [ChipNote]) -> Double {
        notes.map { $0.start + $0.length }.max() ?? 0
    }

    /// Muestras mono entre -1 y 1. `semitones` sube o baja todo el efecto.
    static func render(_ notes: [ChipNote], semitones: Int = 0) -> [Float] {
        let total = Int(duration(of: notes) * sampleRate)
        guard total > 0 else { return [] }
        var out = [Float](repeating: 0, count: total)
        let shift = pow(2, Double(semitones) / 12)

        for (index, note) in notes.enumerated() {
            let first = Int(note.start * sampleRate)
            let count = min(Int(note.length * sampleRate), total - first)
            guard count > 1 else { continue }
            let f0 = max(1, note.from * shift), f1 = max(1, note.to * shift)
            let ratio = f1 / f0
            let attack = max(1, Int(0.002 * sampleRate))
            let hold = Int(Double(count) * min(1, max(0, note.hold)))
            var phase = 0.0
            var noise = SoloArcadeRandom(seed: UInt64(index) &* 977 &+ UInt64(f0))
            var held: Float = 1
            out.withUnsafeMutableBufferPointer { buffer in
                for k in 0..<count {
                    let t = Double(k) / Double(count)
                    phase += f0 * pow(ratio, t) / sampleRate
                    let wrapped = phase >= 1
                    if wrapped { phase -= phase.rounded(.down) }
                    var s: Float
                    switch note.wave {
                    case .square(let duty):
                        s = Float(phase) < duty ? 1 : -1
                    case .triangle:
                        s = Float(4 * abs(phase - 0.5) - 1)
                    case .noise:
                        if wrapped || k == 0 { held = Float.random(in: -1...1, using: &noise) }
                        s = held
                    }
                    var env: Float = 1
                    if k < attack { env = Float(k) / Float(attack) }
                    if k > hold {
                        let d = 1 - Float(k - hold) / Float(count - hold)
                        env *= d * d
                    }
                    buffer[first + k] += s * env * note.volume
                }
            }
        }

        // Pasa bajos suave (quita el filo digital) y límite blando para que nunca sature.
        var last: Float = 0
        for k in out.indices {
            last += (out[k] - last) * 0.62
            out[k] = tanhf(last * 1.2) * 0.8
        }
        return out
    }
}
