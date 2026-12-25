//
//  GraphRange.swift
//  PlumaPlot
//

import CoreGraphics

/// A part of an axis to shade. An end is missing while it is still being typed.
struct GraphRange: Equatable {
    let axis: MathExpression.Axis
    let start: Double?
    let end: Double?

    /// The shaded area, if both ends are there and in order. It ends just outside the view when the
    /// range is longer.
    func frame(in viewport: GraphViewport, size: CGSize) -> CGRect? {
        guard let start, let end, start < end else { return nil }
        let first = position(of: start, in: viewport, size: size)
        let last = position(of: end, in: viewport, size: size)
        return switch axis {
        case .horizontal: CGRect(x: first, y: 0, width: last - first, height: size.height)
        // Up is towards smaller positions on screen.
        case .vertical: CGRect(x: 0, y: last, width: size.width, height: first - last)
        }
    }

    /// The lines across the view where the range starts and ends.
    func edges(in viewport: GraphViewport, size: CGSize) -> [[CGPoint]] {
        [start, end].compactMap { $0 }.map { value in
            let position = position(of: value, in: viewport, size: size)
            return switch axis {
            case .horizontal: [CGPoint(x: position, y: 0), CGPoint(x: position, y: size.height)]
            case .vertical: [CGPoint(x: 0, y: position), CGPoint(x: size.width, y: position)]
            }
        }
    }

    private func position(of value: Double, in viewport: GraphViewport, size: CGSize) -> CGFloat {
        let point = viewport.screenPoint(x: value, y: value, in: size)
        return switch axis {
        case .horizontal: point.x.clamped(to: -10...size.width + 10)
        case .vertical: point.y.clamped(to: -10...size.height + 10)
        }
    }
}
