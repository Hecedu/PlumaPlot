//
//  GraphOverlay.swift
//  PlumaPlot
//

import SwiftUI

extension Text {
    /// Such as x, at the end of an axis in 2D or 3D.
    static func axisName(_ name: String) -> Text {
        Text(name).font(.system(.title3, design: .serif).italic()).foregroundStyle(.primary)
    }
}

/// What goes on top of the 2D and the 3D graph.
extension GraphicsContext {
    func measured(_ text: Text, in size: CGSize) -> (text: ResolvedText, size: CGSize) {
        let text = resolve(text)
        return (text, text.measure(in: size))
    }

    /// Labels that would cover another label or point are left out; the search panel lists them all.
    /// With hundreds of points there is no room for labels, so it only tries the first ones.
    ///
    /// - Parameter visibleSize: That of the part that the sidebar doesn't cover.
    func drawMarkers(
        _ markers: [(center: CGPoint, isHighlighted: Bool, label: () -> String)], color: Color,
        visibleSize: CGSize
    ) {
        let background = Color(nsColor: .textBackgroundColor)
        let bounds = CGRect(origin: .zero, size: visibleSize)
        let points = markers.filter { bounds.insetBy(dx: -6, dy: -6).contains($0.center) }
        // The highlighted one gets its label first.
        let byPriority = points.filter(\.isHighlighted) + points.filter { !$0.isHighlighted }

        let dots = points.prefix(100).map { CGRect(center: $0.center, radius: 6) }
        var labelFrames: [CGRect] = []
        var highlightedLabel: (() -> Void)?
        for (center, isHighlighted, label) in byPriority.prefix(100) {
            let (text, textSize) = measured(
                Text(label()).font(.callout.monospacedDigit()).foregroundStyle(.primary), in: visibleSize
            )
            let width = textSize.width + 12, height = textSize.height + 4
            let gap = isHighlighted ? 12.0 : 9
            // Above the point, or else below it.
            let frames = [center.y - height - gap, center.y + gap].map { y in
                CGRect(
                    x: (center.x - width / 2).clamped(fitting: width, in: visibleSize.width, margin: 4),
                    y: y, width: width, height: height
                )
            }.filter { $0.minY >= 4 }
            let free = frames.first { frame in
                !labelFrames.contains { $0.intersects(frame) } && !dots.contains { $0.intersects(frame) }
            }
            guard let frame = free ?? (isHighlighted ? frames.first : nil) else { continue }
            labelFrames.append(frame)
            let drawLabel = {
                let shape = Path(roundedRect: frame, cornerRadius: height / 2)
                fill(shape, with: .color(background.opacity(0.9)))
                stroke(shape, with: .color(.primary.opacity(0.15)), lineWidth: 1)
                draw(text, in: frame.insetBy(dx: 6, dy: 2))
            }
            if isHighlighted { highlightedLabel = drawLabel } else { drawLabel() }
        }
        for (center, isHighlighted, _) in byPriority.reversed() {
            drawDot(at: center, radius: isHighlighted ? 8 : 5, color: color)
        }
        // It may have had no free place, so nothing may cover it.
        highlightedLabel?()
    }

    /// The ends of a range that is searched.
    func strokeRange(_ path: Path, color: Color) {
        stroke(path, with: .color(color.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
    }

    /// With an outline in the background color.
    func drawDot(at center: CGPoint, radius: Double, color: Color) {
        // Core Graphics misbehaves with astronomically distant points.
        guard clipBoundingRect.insetBy(dx: -9, dy: -9).contains(center) else { return }
        let dot = CGRect(center: center, radius: radius)
        fill(
            Path(ellipseIn: dot.insetBy(dx: -2, dy: -2)), with: .color(Color(nsColor: .textBackgroundColor))
        )
        fill(Path(ellipseIn: dot), with: .color(color))
    }

    /// The values of a point that is traced. Stays in view when the point leaves it.
    func drawPopup(_ label: String, at center: CGPoint, color: Color, visibleSize: CGSize) {
        let background = Color(nsColor: .textBackgroundColor)
        let (text, textSize) = measured(
            Text(label).font(.body.monospacedDigit()).foregroundStyle(.primary), in: visibleSize
        )
        // Wide enough for most values, so it doesn't change size all the time.
        let width = max(textSize.width, 104) + 20, height = textSize.height + 12, gap = 14.0
        let anchor = CGPoint(
            x: center.x.clamped(to: 0...visibleSize.width), y: center.y.clamped(to: 0...visibleSize.height)
        )
        let isAbove = anchor.y - gap - height >= 4
        let frame = CGRect(
            x: (anchor.x - width / 2).clamped(fitting: width, in: visibleSize.width, margin: 4),
            y: isAbove ? anchor.y - gap - height : anchor.y + gap,
            width: width, height: height
        )
        let shape = Path(roundedRect: frame, cornerRadius: 8)
        fill(shape, with: .color(background.opacity(0.95)))
        stroke(shape, with: .color(color), lineWidth: 1.5)
        draw(text, in: frame.insetBy(dx: 10, dy: 6))
    }
}
