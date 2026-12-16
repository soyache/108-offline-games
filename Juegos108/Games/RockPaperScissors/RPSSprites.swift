/// Dibujos de piedra, papel y tijera (letras de `PixelSprite`).
extension RPSHand {
    var sprite: [String] {
        switch self {
        case .rock: [
            "................",
            "................",
            ".....AAAAAA.....",
            "...AAWWAAAAAA...",
            "..AAWWAAAAAAAA..",
            "..AWWAAAAAAAAA..",
            ".AAWAAAAAAAAAAA.",
            ".AAAAAAAAAKAAAA.",
            ".AAAAAAAAKKAAAA.",
            ".AAAAAAAAKAAAAA.",
            ".AAKAAAAAAAAAAA.",
            "..AAKAAAAAAAAA..",
            "..AAAAAAAAAAAA..",
            "....AAAAAAAA....",
            "................",
            "................",
        ]
        case .paper: [
            "................",
            "..WWWWWWWWWW....",
            "..WWWWWWWWWWA...",
            "..WWWWWWWWWWAA..",
            "..WWWWWWWWWWWW..",
            "..WBBBBBBWWWWW..",
            "..WWWWWWWWWWWW..",
            "..WBBBBBBBBBBW..",
            "..WWWWWWWWWWWW..",
            "..WBBBBBBBBBBW..",
            "..WWWWWWWWWWWW..",
            "..WBBBBBBBBWWW..",
            "..WWWWWWWWWWWW..",
            "..WBBBBBBBBBBW..",
            "..WWWWWWWWWWWW..",
            "................",
        ]
        case .scissors: [
            "................",
            "..CC........CC..",
            "..CCC......CCC..",
            "...CCC....CCC...",
            "....CCC..CCC....",
            ".....CCCCCC.....",
            "......CWWC......",
            "......CWWC......",
            ".....RRCCRR.....",
            "..RRRRR..RRRRR..",
            ".RRRRRR..RRRRRR.",
            ".RR..RR..RR..RR.",
            ".RR..RR..RR..RR.",
            ".RRRRRR..RRRRRR.",
            "..RRRR....RRRR..",
            "................",
        ]
        }
    }
}
