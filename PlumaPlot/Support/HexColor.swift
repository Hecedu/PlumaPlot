//
//  HexColor.swift
//  PlumaPlot
//

import SwiftUI

nonisolated extension Color {
    init(hex: Int) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// As 0xRRGGBB. The closest there is, for colors that only some displays can show.
    var hex: Int {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return 0 }
        return [color.redComponent, color.greenComponent, color.blueComponent].reduce(0) {
            $0 << 8 | Int(($1.clamped(to: 0...1) * 255).rounded())
        }
    }
}
