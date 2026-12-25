//
//  LineStyle.swift
//  PlumaPlot
//

import SwiftUI

enum LineStyle: String, CaseIterable {
    case solid = "Solid", dashed = "Dashed", dotted = "Dotted"

    /// Longer for thicker lines, whose round ends take up part of the gaps.
    func stroke(width: Double) -> StrokeStyle {
        let unit = max(width, 1.5)
        let dash: [CGFloat] = switch self {
        case .solid: []
        case .dashed: [3 * unit, 3 * unit]
        case .dotted: [0, 2.5 * unit]
        }
        return StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash)
    }
}
