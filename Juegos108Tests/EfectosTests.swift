import Foundation
import SwiftUI
import Testing
@testable import Juegos108

/// Sonidos y efectos visuales.
@MainActor
struct EfectosTests {
    @Test(arguments: Sfx.allCases)
    func cadaSonidoSeOyeYNoSatura(_ sfx: Sfx) {
        let samples = ChipSynth.render(sfx.notes)
        let seconds = Double(samples.count) / ChipSynth.sampleRate
        #expect(seconds > 0.02 && seconds < 1.6)
        #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 })
        #expect((samples.map(abs).max() ?? 0) > 0.1, "casi no se oye")
        // Termina en silencio: sin chasquido al cortar.
        #expect(abs(samples.last ?? 1) < 0.02)
    }

    @Test func noHayDosSonidosIguales() {
        let all = Sfx.allCases
        for (i, a) in all.enumerated() {
            for b in all.dropFirst(i + 1) { #expect(a.notes != b.notes, "\(a) y \(b) suenan igual") }
        }
    }

    @Test func subirDeTonoNoCambiaLaDuracion() {
        func crossings(_ s: [Float]) -> Int { zip(s, s.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count }
        let low = ChipSynth.render(Sfx.cuenta.notes), high = ChipSynth.render(Sfx.cuenta.notes, semitones: 12)
        #expect(low.count == high.count)
        #expect(abs(Double(crossings(high)) / Double(crossings(low)) - 2) < 0.1)
    }

    @Test func elAjusteDeSonidoSeRecuerda() throws {
        let name = "prueba-sonido-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(AjustesSonido(defaults: defaults).activo)
        AjustesSonido(defaults: defaults).activo = false
        #expect(!AjustesSonido(defaults: defaults).activo)
        Sonido.setEnabled(true)
    }

    @Test func lasChispasTienenTopeYSeApagan() {
        let fx = Chispas()
        for _ in 0..<50 { fx.estallido(en: .zero, color: .red, cantidad: 40) }
        #expect(fx.chispas.count == Chispas.maximo)
        fx.onda(en: .zero, color: .red)
        for _ in 0..<40 { fx.avanza(0.05) }
        #expect(fx.isEmpty)
    }

    @Test func comerLanzaChispasEnLaSerpiente() {
        let engine = SerpienteEngine(seed: 3)
        while engine.eaten == 0, !engine.isOver { engine.advance() }
        #expect(engine.eaten == 1)
        #expect(!engine.fx.isEmpty)
    }
}

@MainActor
struct PenalesPapelesTests {
    /// Durante el festejo, quien pateó sigue siendo el pateador (antes se invertían los papeles).
    @Test func losPapelesNoCambianDuranteElFestejo() async throws {
        let helper = ProfileStore(fileURL: nil)
        let session = GameSession(definition: PenaltiesModule.definition, players: helper.resolve([.guest(1), .guest(2)]), store: nil)
        let game = PenaltiesGame(session: session)
        let k = game.kicker
        let zone = PenaltyZone(0)
        game.choose(zone, by: k)
        game.choose(zone, by: 1 - k)
        var vioResultado = false
        for _ in 0..<200 {
            if case .result = game.phase { vioResultado = true; #expect(game.kicker == k) }
            if vioResultado, game.phase == .choosing { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(vioResultado)
        #expect(game.kicker == 1 - k)
    }
}
