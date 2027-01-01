//
//  FractalPalette.swift
//  PlumaPlot
//

/// Colors for the outside of a set, which repeat. The inside is always black.
nonisolated struct FractalPalette: Identifiable, Equatable {
    /// Stays the same when one's own is renamed. For those that come with the app, it is the name.
    let id: String
    let name: String
    /// Evenly spaced, as 0xRRGGBB. After the last one comes the first again.
    let stops: [Int]
    /// All colors in between, as 0xRRGGBB.
    let colors: [UInt32]

    /// Whether it is one's own, to change and delete.
    var isCustom: Bool { !Self.all.contains { $0.id == id } }

    /// How many colors one's own can have.
    static let stopCounts = 2...8

    /// Whether one's own can have these colors.
    static func areValid(_ stops: [Int]) -> Bool {
        stopCounts.contains(stops.count) && stops.allSatisfy((0...0xFFFFFF).contains)
    }

    static let inside: UInt32 = 0

    /// Similar ones are next to each other: from blue over green, yellow and red to purple, then those
    /// of many colors, and the plain ones.
    static let all = [
        FractalPalette("Dusk", [0x0B1035, 0x2A5BC8, 0xE8F4FF, 0xF7B23B, 0x5A1A3C]),
        FractalPalette("Midnight", [0x050A1F, 0x16337A, 0x4FA3E0, 0xF3E9C6, 0x22204F]),
        FractalPalette("Delft", [0xF4F1E8, 0x9DB8DC, 0x1F4E9E, 0x0A1E4D]),
        FractalPalette("Glacier", [0x0A2A43, 0x3E8FB8, 0xCFEFFA, 0xFFFFFF, 0x7BA7C9]),
        FractalPalette("Reef", [0x023047, 0x219EBC, 0xFFB4A2, 0xFF6B5E, 0x0B5563]),
        FractalPalette("Lagoon", [0x04222E, 0x0F8B8D, 0xD9F7E8, 0x2D6BB0]),
        FractalPalette("Peacock", [0x041C2C, 0x00646B, 0x17B794, 0xF4D35E, 0x3B2A7A]),
        FractalPalette("Aurora", [0x030B1E, 0x0C5F5A, 0x4BE08A, 0xD7FBC1, 0x7A3FC0]),
        FractalPalette("Firefly", [0x060A08, 0x12301F, 0xC6F432, 0xFFFBD0, 0x1F5C4A]),
        FractalPalette("Forest", [0x0B1F14, 0x2E6B3A, 0xA9C86A, 0xF3EFC9, 0x6B4423]),
        FractalPalette("Matcha", [0xF7F3E3, 0xB9CC8C, 0x5E8240, 0x22351F]),
        FractalPalette("Verdigris", [0x0C3A38, 0x5FB8A4, 0xF0C9A0, 0xB5633A, 0x2B1A12]),
        FractalPalette("Honey", [0x2A1503, 0xB8690F, 0xFFC83D, 0xFFF3C4, 0x6E3510]),
        FractalPalette("Sahara", [0x3B1F14, 0xC17F45, 0xF2DCB3, 0x87A5B4, 0x2F3E55]),
        FractalPalette("Ember", [0x1A0508, 0xA11D0E, 0xF48C1F, 0xFFF2C2, 0x8A3B2A]),
        FractalPalette("Lava", [0x0A0203, 0x5C0A0A, 0xF0310F, 0xFFB300, 0x2B0A12]),
        FractalPalette("Garnet", [0x17040A, 0x8A0F2E, 0xE8718D, 0xFFE7E0, 0x3B0B2B]),
        FractalPalette("Flamingo", [0x2A0F2E, 0xE0457B, 0xFFB3A7, 0xFFF4DE, 0x2A8C8C]),
        FractalPalette("Sakura", [0xFFF5F6, 0xF7B6C8, 0xC94F7C, 0x4A1B3A]),
        FractalPalette("Sunset", [0x1B1240, 0x8E2A6B, 0xF2545B, 0xFFC15E, 0x3D2C73]),
        FractalPalette("Orchid", [0x1B0B33, 0x8E3BC4, 0xFFC9E6, 0x3C4FC2]),
        FractalPalette("Amethyst", [0x120822, 0x4B2A8C, 0xA98BEB, 0xF4ECFF, 0x2B5C8A]),
        FractalPalette("Iris", [0x0E1440, 0x5560D6, 0xC7B8FF, 0xFFE9A8, 0x6A2E82]),
        FractalPalette("Nebula", [0x05030F, 0x3A1470, 0xE0368C, 0xFFB86B, 0x1A6FA8]),
        FractalPalette("Neon", [0x08001A, 0xFF1FA0, 0x29F0FF, 0xF6FF5A, 0x4A00D8]),
        FractalPalette("Mosaic", [0x0B2C6B, 0xD62839, 0xFFC43D, 0x1B9A59, 0x5B1E8C]),
        FractalPalette("Spectrum", [0xE5383B, 0xF9A03F, 0xF7E04B, 0x4CB963, 0x2F7FD8, 0x8A3FC4]),
        FractalPalette("Opal", [0xE8F7F4, 0xB8D8F0, 0xE9C6EC, 0xFFE3C7, 0x6C7FB8]),
        FractalPalette("Sepia", [0x1F140C, 0x6F4E32, 0xD2B48C, 0xFBF3E1]),
        FractalPalette("Graphite", [0x1C1C1E, 0xF5F5F5]),
    ]

    private init(_ name: String, _ stops: [Int]) {
        self.init(id: name, name: name, stops: stops)
    }

    init(id: String, name: String, stops: [Int]) {
        self.id = id
        self.name = name
        self.stops = stops
        colors = (0..<2048).map { index in
            let position = Double(index) / 2048 * Double(stops.count)
            let (one, other) = (stops[Int(position)], stops[(Int(position) + 1) % stops.count])
            let fraction = position - position.rounded(.down)
            return [16, 8, 0].reduce(0) { color, shift in
                let start = Double(one >> shift & 0xFF), end = Double(other >> shift & 0xFF)
                return color | UInt32((start + (end - start) * fraction).rounded()) << UInt32(shift)
            }
        }
    }

    /// Where in `colors` the one for a point is. Those that settle elsewhere start with another color.
    static func index(at escape: FractalEscape) -> Int {
        // Close to the set, times are longer and further apart. The root evens that out.
        let cycles = ((escape.time + 4).squareRoot() - 2) * 0.2 + escape.turn
        return Int(cycles * 2048) & 2047
    }

    /// With one more at the end. As it is halfway to the first color, the others keep blending.
    var stopsWithAnother: [Int] {
        guard let first = stops.first, let last = stops.last else { return stops }
        return stops + [[16, 8, 0].reduce(0) { color, shift in
            color | (((first >> shift & 0xFF) + (last >> shift & 0xFF)) / 2) << shift
        }]
    }

    /// The colors in between follow from the others.
    static func == (one: Self, other: Self) -> Bool {
        one.id == other.id && one.name == other.name && one.stops == other.stops
    }
}
