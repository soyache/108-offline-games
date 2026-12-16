import SwiftUI

/// Barcos en píxeles, vistos desde arriba con la proa a la derecha: 10 píxeles por casilla.
/// Letras de `PixelSprite`; `P` es el color del jugador.
enum BattleshipSprites {
    static let pixelsPerCell = 10

    static let portaaviones = [
        "..KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK........",
        ".KAAAAAAAAAAAAAAAAAAAAAAAAWWCCCWWWAAAAAAAAKKK.....",
        "KAASSSSSPSSSSSSPSSSSSSPSSSWWWWWWRWSSSSSSSSSAAKK...",
        "KAASSSSPPPSSSSPPPSSSSPPPSSSSSSSSSSSSSSSSSSSYAAAKK.",
        "KAASSSSSPSSSSSSPSSSSSSPSSSSSSSSSSSSSSSSSSSSYAAAAAK",
        "KAASSWWSSWWSSWWSSWWSSWWSSWWSSWWSSWWSSWWSSWWYAAAAAK",
        "KAASSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSYAAAKK.",
        "KAASSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSAAKK...",
        ".KAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKKK.....",
        "..KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK........",
    ]

    static let acorazado = [
        "..KKKKKKKKKKKKKKKKKKKKKKKKKK............",
        ".KAAAAAAAAAAAAAAAAAAAAAAAAAAKKKKK.......",
        "KAAAAAAAAAAAAWWWWWWWWAAAAAAAAAAAAKKK....",
        "KAAPPPKWWKPPPWWCCCCWWPKKKPPKWWKAAAAAKKK.",
        "KAASSSWWWWPPPWWCKKCWWPKRKPPWWWWSSSSAAAAK",
        "KAASSSWWWWPPPWWCKKCWWPKRKPPWWWWSSSSAAAAK",
        "KAAPPPKWWKPPPWWCCCCWWPKKKPPKWWKAAAAAKKK.",
        "KAAAAAAAAAAAAWWWWWWWWAAAAAAAAAAAAKKK....",
        ".KAAAAAAAAAAAAAAAAAAAAAAAAAAKKKKK.......",
        "..KKKKKKKKKKKKKKKKKKKKKKKKKK............",
    ]

    static let crucero = [
        "..............................",
        "..KKKKKKKKKKKKKKKKKKK.........",
        ".KAAAAAAAAAAAAAAAAAAAKKKK.....",
        "KAAPPPPPPWWWCCWPPPKWWKAAAKKK..",
        "KAAPPKOKPWWWCCWPPPWWWWSSSAAAK.",
        "KAAPPKOKPWWWCCWPPPWWWWSSSAAAK.",
        "KAAPPPPPPWWWCCWPPPKWWKAAAKKK..",
        ".KAAAAAAAAAAAAAAAAAAAKKKK.....",
        "..KKKKKKKKKKKKKKKKKKK.........",
        "..............................",
    ]

    static let submarino = [
        "..............................",
        "..KK..........................",
        ".KPPKKKKKKKKKKKKKKKKKKKK......",
        ".KPPPPPPPPPPWWWWWWWPPPPPKKK...",
        "KAAPPPPKPKPPWWKKKYWPPPKPKPPK..",
        "KAAPPPPPPPPPWWKKKWWPPPPPPPPK..",
        ".KPPPPPPPPPPWWWWWWWPPPPPKKK...",
        ".KPPKKKKKKKKKKKKKKKKKKKK......",
        "..KK..........................",
        "..............................",
    ]

    static let lancha = [
        "....................",
        "..KKKKKKKKKK........",
        ".KAAAAAAAAAAKKKK....",
        "KAAPPPWWWCPPAAAAKK..",
        "KAAOOPWWWCPPKSSAAAK.",
        "KAAOOPWWWCPPKKAAAAK.",
        "KAAPPPWWWCPPAAAAKK..",
        ".KAAAAAAAAAAKKKK....",
        "..KKKKKKKKKK........",
        "....................",
    ]

    /// Llamarada sobre una casilla tocada.
    static let fuego = [
        "....R.....",
        ".R..RR..R.",
        "..RROOR.R.",
        "..ROOOOR..",
        ".ROOYYOOR.",
        ".ROYWWYOR.",
        "RROYWWYORR",
        ".ROOYYOOR.",
        "..RROOORR.",
        "....RR....",
    ]

    /// Tachado sobre cada casilla de un barco destruido.
    static let tachado = [
        "..........",
        ".KKK..KKK.",
        ".KRRKKRRK.",
        ".KRRRRRRK.",
        "..KRRRRK..",
        "..KRRRRK..",
        ".KRRRRRRK.",
        ".KRRKKRRK.",
        ".KKK..KKK.",
        "..........",
    ]

    /// El barco número `index` de la flota. Los dos de tres casillas son distintos.
    static func rows(length: Int, index: Int) -> [String] {
        switch length {
        case 5...: portaaviones
        case 4: acorazado
        case 3: index == 3 ? submarino : crucero
        default: lancha
        }
    }

    /// Parado: la proa queda arriba.
    static func vertical(_ rows: [String]) -> [String] {
        let letters = rows.map(Array.init)
        let width = letters.first?.count ?? 0
        return (0..<width).map { y in String(letters.map { $0[width - 1 - y] }) }
    }

    /// Hundido: el mismo dibujo en gris quemado, apagado. El rojo y las llamas son de los que siguen a flote.
    static func hundido(_ rows: [String]) -> [String] {
        let quemado: [Character: Character] = ["W": "A", "C": "K", "Y": "S", "O": "S", "R": "S", "P": "S", "A": "S", "S": "K"]
        return rows.map { String($0.map { quemado[$0] ?? $0 }) }
    }

    /// Imagen lista para dibujar; la caché de `PixelSpriteCache` evita repetirla.
    @MainActor
    static func image(of ship: BattleshipShip, index: Int, color: Color, sunk: Bool) -> Image {
        var rows = rows(length: ship.length, index: index)
        if sunk { rows = hundido(rows) }
        if !ship.isHorizontal { rows = vertical(rows) }
        return Image(uiImage: PixelSpriteCache.image(rows: rows, tint: color)).interpolation(.none)
    }
}
