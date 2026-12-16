import AVFoundation
import Observation
import os
import UIKit

/// Interruptor de sonido de toda la app. Se recuerda entre partidas.
@MainActor
@Observable
final class AjustesSonido {
    static let shared = AjustesSonido()
    static let key = "sonidoActivo"

    var activo: Bool {
        didSet {
            defaults.set(activo, forKey: Self.key)
            Sonido.setEnabled(activo)
        }
    }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        activo = defaults.object(forKey: Self.key) as? Bool ?? true
    }
}

/// Reproduce los efectos de `Sfx`. Uso: `Sonido.play(.ficha)`.
///
/// - `notas` sube o baja el efecto en semitonos (rachas, combos, piezas más grandes).
/// - `volumen` (0…1) aleja lo que pasa lejos del jugador.
/// - Respeta el interruptor de silencio del teléfono y no corta la música de otras apps.
/// - Todo el audio vive en su propia cola: nunca frena el dibujo del juego.
enum Sonido {
    private static let mixer = Mezclador()

    /// Calcula los efectos y prende el audio antes del primer toque.
    @MainActor static func preparar() {
        mixer.setEnabled(AjustesSonido.shared.activo)
        mixer.warmUp()
    }

    static func play(_ sfx: Sfx, notas: Int = 0, volumen: Float = 1) {
        mixer.play(sfx, semitones: min(24, max(-24, notas)), volume: volumen)
    }

    /// El mismo efecto varias veces, cada vez más agudo: fichas que se voltean, casillas que se abren.
    @MainActor static func racha(_ sfx: Sfx, veces: Int, cada: Duration = .milliseconds(55), sube: Int = 2, volumen: Float = 0.8) {
        guard veces > 0 else { return }
        Task {
            for k in 0..<min(veces, 10) {
                play(sfx, notas: k * sube, volumen: volumen)
                try? await Task.sleep(for: cada)
            }
        }
    }

    static func setEnabled(_ on: Bool) { mixer.setEnabled(on) }
}

private final class Mezclador: @unchecked Sendable {
    private struct Key: Hashable { let sfx: Sfx; let semitones: Int }

    private let queue = DispatchQueue(label: "juegos108.sonido", qos: .userInteractive)
    // Todo lo de abajo se usa solo dentro de `queue`.
    private var engine: AVAudioEngine?
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var buffers: [Key: AVAudioPCMBuffer] = [:]
    private var lastPlayed: [Sfx: TimeInterval] = [:]
    private let log = Logger(subsystem: "com.soyache.juegos108", category: "sonido")
    private var enabled = true
    private var background = false
    private let format = AVAudioFormat(standardFormatWithSampleRate: ChipSynth.sampleRate, channels: 1)!
    /// En las pruebas no se abre el audio.
    private let muted = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.background = true; self?.engine?.pause() }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.background = false }
        }
        // Al conectar audífonos o terminar una llamada el motor se detiene: se rearma en el próximo efecto.
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.engine = nil; self?.voices = [] }
        }
    }

    func setEnabled(_ on: Bool) {
        queue.async {
            self.enabled = on
            if !on { self.voices.forEach { $0.stop() } }
        }
    }

    func warmUp() {
        guard !muted else { return }
        queue.async {
            for sfx in Sfx.allCases { _ = self.buffer(Key(sfx: sfx, semitones: 0)) }
            if self.enabled { _ = self.startIfNeeded() }
        }
    }

    func play(_ sfx: Sfx, semitones: Int, volume: Float) {
        guard !muted else { return }
        queue.async {
            guard self.enabled, !self.background else { return }
            // El mismo efecto muchas veces en un instante solo ensucia.
            let now = ProcessInfo.processInfo.systemUptime
            if let last = self.lastPlayed[sfx], now - last < 0.03 { return }
            self.lastPlayed[sfx] = now
            guard let buffer = self.buffer(Key(sfx: sfx, semitones: semitones)), self.startIfNeeded() else { return }
            let voice = self.voices[self.nextVoice]
            self.nextVoice = (self.nextVoice + 1) % self.voices.count
            voice.volume = volume
            voice.scheduleBuffer(buffer, at: nil, options: .interrupts)
            voice.play()
        }
    }

    private func buffer(_ key: Key) -> AVAudioPCMBuffer? {
        if let ready = buffers[key] { return ready }
        let samples = ChipSynth.render(key.sfx.notes, semitones: key.semitones)
        guard !samples.isEmpty, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        buffers[key] = buffer
        return buffer
    }

    private func startIfNeeded() -> Bool {
        if let engine, engine.isRunning { return true }
        // `.ambient`: respeta el interruptor de silencio y se mezcla con la música de otras apps.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        if engine == nil {
            let engine = AVAudioEngine()
            voices = (0..<12).map { _ in
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
                return node
            }
            engine.mainMixerNode.outputVolume = 0.7
            self.engine = engine
        }
        do {
            try engine?.start()
            log.debug("Audio listo: \(self.buffers.count) efectos")
        } catch {
            log.error("No se pudo prender el audio: \(error.localizedDescription)")
            return false
        }
        return engine?.isRunning ?? false
    }
}
