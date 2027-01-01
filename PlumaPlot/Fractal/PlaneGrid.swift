//
//  PlaneGrid.swift
//  PlumaPlot
//

import SwiftUI

/// Where the lines, numbers and names of a grid go. The plane can be turned, but texts stay upright.
nonisolated struct PlaneGridLayout {
    struct Line: Equatable {
        /// A real or imaginary part.
        let value: Double
        /// A little outside of the picture.
        let start: CGPoint
        let end: CGPoint

        var isAxis: Bool { value == 0 }
    }

    struct Number: Equatable {
        let text: String
        let frame: CGRect
    }

    /// With the same real part, from the lowest to the highest. Vertical if the plane is upright.
    let columns: [Line]
    /// With the same imaginary part, from the lowest to the highest.
    let rows: [Line]
    private let spacing: GridSpacing
    /// Between two lines on screen.
    private let lineDistance: Double
    /// Where the axes cross, which can be far out of view.
    private let origin: CGPoint
    /// Where they point on screen.
    private let realAxis: CGVector
    private let imaginaryAxis: CGVector

    /// Between numbers or names and the edge or their axis.
    private static let margin = 5.0
    /// Between two numbers.
    private static let gap = 12.0

    /// - Parameter viewport: That of all of the picture.
    init(viewport: GraphViewport, size: CGSize) {
        let spacing = GridSpacing(scale: viewport.scale)
        self.spacing = spacing
        lineDistance = spacing.major * viewport.scale
        origin = viewport.screenPoint(x: 0, y: 0, in: size)

        var upright = viewport
        upright.center(on: .zero)
        func direction(_ x: Double, _ y: Double) -> CGVector {
            let point = upright.screenPoint(x: x / viewport.scale, y: y / viewport.scale, in: .zero)
            return CGVector(dx: point.x, dy: point.y)
        }
        realAxis = direction(1, 0)
        imaginaryAxis = direction(0, 1)

        let corners = [(0, 0), (1, 0), (0, 1), (1, 1)].map { x, y in
            viewport.mathPoint(at: CGPoint(x: x * size.width, y: y * size.height), in: size)
        }
        // So that the ends of turned lines can't be seen.
        let frame = CGRect(origin: .zero, size: size).insetBy(dx: -4, dy: -4)
        func lines(
            among values: [CGFloat], along axis: CGVector, through point: (Double) -> CGPoint
        ) -> [Line] {
            Self.multiples(of: spacing.major, among: values).compactMap { value in
                let point = point(value)
                return Self.part(of: point, along: axis, in: frame).map {
                    Line(value: value, start: point + $0.lowerBound * axis, end: point + $0.upperBound * axis)
                }
            }
        }
        // Next to the middle, as the origin can be too far away to be precise.
        let center = viewport.center
        columns = lines(among: corners.map(\.x), along: imaginaryAxis) {
            viewport.screenPoint(x: $0, y: center.y, in: size)
        }
        rows = lines(among: corners.map(\.y), along: realAxis) {
            viewport.screenPoint(x: center.x, y: $0, in: size)
        }
    }

    /// Those between the lowest and the highest. None if they are too large for Double to tell them apart.
    private static func multiples(of step: Double, among values: [CGFloat]) -> [Double] {
        guard let start = values.min(), let end = values.max() else { return [] }
        let first = (start / step).rounded(.up), last = (end / step).rounded(.down)
        guard first <= last, max(abs(first), abs(last)) < 1e15 else { return [] }
        return (Int(first)...Int(last)).map { Double($0) * step }
    }

    /// The part of a line that is in a frame, as distances from the point it goes through.
    private static func part(
        of point: CGPoint, along direction: CGVector, in frame: CGRect
    ) -> ClosedRange<Double>? {
        (-.infinity ... .infinity)
            .part(from: point.x, changingBy: direction.dx, within: frame.minX...frame.maxX)?
            .part(from: point.y, changingBy: direction.dy, within: frame.minY...frame.maxY)
    }

    /// Where the middle of a text can be for it to be in the area. A single place if there is no room.
    private static func middles(of size: CGSize, in area: CGRect) -> CGRect {
        CGRect(
            x: area.minX + size.width / 2, y: area.minY + size.height / 2,
            width: max(0, area.width - size.width), height: max(0, area.height - size.height)
        )
    }

    /// From a line to the middle of a text next to it.
    private static func reach(of size: CGSize, along direction: CGVector) -> Double {
        abs(direction.dx) * size.width / 2 + abs(direction.dy) * size.height / 2
    }

    // MARK: Names

    /// Where the real and the imaginary axis end, on the other side than the numbers.
    func nameFrames(re: CGSize, im: CGSize, in area: CGRect) -> (re: CGRect, im: CGRect) {
        let inner = area.insetBy(dx: Self.margin, dy: Self.margin)
        // They are left out if they aren't in the area.
        guard !inner.isEmpty else {
            return (CGRect(origin: area.origin, size: re), CGRect(origin: area.origin, size: im))
        }
        let reFrame = nameFrame(re, along: realAxis, beside: imaginaryAxis, margin: Self.margin, in: inner)
        var imFrame = nameFrame(
            im, along: imaginaryAxis, beside: realAxis, margin: 2 * Self.margin, in: inner
        )
        // Both can be in the same corner.
        if imFrame.insetBy(dx: -Self.margin, dy: 0).intersects(reFrame) {
            let below = reFrame.maxY + Self.margin
            imFrame.origin.y = below + im.height <= inner.maxY
                ? below : reFrame.minY - Self.margin - im.height
        }
        return (reFrame, imFrame)
    }

    private func nameFrame(
        _ size: CGSize, along axis: CGVector, beside side: CGVector, margin: Double, in area: CGRect
    ) -> CGRect {
        let middles = Self.middles(of: size, in: area)
        let start = origin + (margin + Self.reach(of: size, along: side)) * side
        if let part = Self.part(of: start, along: axis, in: middles) {
            return CGRect(center: start + part.upperBound * axis, size: size)
        }
        // The corner that is far along the axis and close to it.
        func score(_ corner: CGPoint) -> Double {
            let x = corner.x - start.x, y = corner.y - start.y
            return x * axis.dx + y * axis.dy - abs(x * side.dx + y * side.dy)
        }
        let corners = [
            CGPoint(x: middles.maxX, y: middles.minY), CGPoint(x: middles.minX, y: middles.minY),
            CGPoint(x: middles.minX, y: middles.maxY), CGPoint(x: middles.maxX, y: middles.maxY),
        ]
        return CGRect(center: corners.max { score($0) < score($1) } ?? corners[0], size: size)
    }

    // MARK: Numbers

    /// Next to their axis, or at the edge if it is out of view. Numbers without enough room are left out.
    func numbers(
        in area: CGRect, avoiding covered: [CGRect], measure: (String) -> CGSize
    ) -> [Number] {
        let inner = area.insetBy(dx: Self.margin, dy: Self.margin)
        // An empty one can't be inset.
        guard !inner.isEmpty else { return [] }
        var numbers: [Number] = []

        /// - Parameters:
        ///   - axis: The one that the numbers are on.
        ///   - side: Where they are from there, along their lines.
        func add(_ lines: [Line], on axis: CGVector, side: CGVector) {
            let texts = lines.map { (line: $0, text: spacing.label(for: $0.value)) }
            let sizes = texts.map { measure($0.text) }
            let largest = CGSize(
                width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).max() ?? 0
            )
            let interval = interval(of: largest, along: axis)
            for ((line, text), size) in zip(texts, sizes) where !line.isAxis {
                guard Int((line.value / spacing.major).rounded()).isMultiple(of: interval) else { continue }
                let middles = Self.middles(of: size, in: inner)
                guard size.width <= inner.width, size.height <= inner.height,
                      let part = Self.part(of: line.start, along: side, in: middles) else { continue }
                let crossing = (origin.x - line.start.x) * side.dx + (origin.y - line.start.y) * side.dy
                let place = (crossing + Self.margin + Self.reach(of: size, along: side)).clamped(to: part)
                let frame = CGRect(center: line.start + place * side, size: size)
                let taken = covered + numbers.map(\.frame)
                guard !taken.contains(where: { $0.insetBy(dx: -4, dy: -2).intersects(frame) }) else { continue }
                numbers.append(Number(text: text, frame: frame))
            }
        }
        add(columns, on: realAxis, side: -1 * imaginaryAxis)
        add(rows, on: imaginaryAxis, side: -1 * realAxis)
        return numbers
    }

    /// Every line gets a number, or only every second, fifth or tenth if they are wide. Always the same
    /// ones, so that numbers don't come and go while panning.
    private func interval(of size: CGSize, along axis: CGVector) -> Int {
        [1, 2, 5].first {
            let step = Double($0) * lineDistance
            return step * abs(axis.dx) >= size.width + Self.gap
                || step * abs(axis.dy) >= size.height + Self.gap
        } ?? 10
    }
}

/// Lines at round numbers over a fractal, with numbers and names at the axes.
struct PlaneGrid: View {
    /// That of all of the picture, with the covered part.
    let viewport: GraphViewport
    /// What the points of the plane are.
    let variableName: String
    /// How much the sidebar covers on the right. Numbers and names stay clear of it.
    var coveredWidth = 0.0
    /// The heights of the window's buttons at the top and the bottom, to stay clear of them too.
    var topInset = 0.0
    var bottomInset = 0.0
    /// That of the small picture, which would hide a part of numbers.
    var coveredFrame = CGRect.null
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Canvas { context, size in
            let layout = PlaneGridLayout(viewport: viewport, size: size)
            drawLines(of: layout, in: context)
            drawLabels(of: layout, in: context, size: size)
        }
        .allowsHitTesting(false)
        // The fields for c in the sidebar can be read instead.
        .accessibilityHidden(true)
    }

    /// Light with a dark outline, to be seen on any color.
    private func drawLines(of layout: PlaneGridLayout, in context: GraphicsContext) {
        var lines = Path(), axes = Path()
        for line in layout.columns + layout.rows {
            let path = Path { $0.addLines([line.start, line.end]) }
            if line.isAxis { axes.addPath(path) } else { lines.addPath(path) }
        }
        let isIncreased = contrast == .increased
        context.stroke(lines, with: .color(.black.opacity(isIncreased ? 0.7 : 0.35)), lineWidth: 3)
        context.stroke(axes, with: .color(.black.opacity(isIncreased ? 0.8 : 0.5)), lineWidth: 4)
        context.stroke(lines, with: .color(.white.opacity(isIncreased ? 0.9 : 0.45)), lineWidth: 1)
        context.stroke(axes, with: .color(.white.opacity(isIncreased ? 1 : 0.9)), lineWidth: 1.5)
    }

    private func drawLabels(
        of layout: PlaneGridLayout, in context: GraphicsContext, size: CGSize
    ) {
        let area = CGRect(
            x: 0, y: topInset, width: max(0, size.width - coveredWidth),
            height: max(0, size.height - topInset - bottomInset)
        )
        // White on it has a contrast of more than 4.5 to 1, even over white.
        func draw(_ text: GraphicsContext.ResolvedText, in frame: CGRect) {
            context.fill(
                Path(roundedRect: frame.insetBy(dx: -3, dy: -1), cornerRadius: 4),
                with: .color(.black.opacity(0.65))
            )
            context.draw(text, in: frame)
        }
        func number(_ text: String) -> (text: GraphicsContext.ResolvedText, size: CGSize) {
            context.measured(Text(text).font(.caption.monospacedDigit()).foregroundStyle(.white), in: size)
        }
        func name(_ part: String) -> (text: GraphicsContext.ResolvedText, size: CGSize) {
            let text = Text("\(part) \(Text(variableName).italic())").font(.system(.title3, design: .serif))
            return context.measured(text.foregroundStyle(.white), in: size)
        }

        let re = name("Re"), im = name("Im")
        let names = layout.nameFrames(re: re.size, im: im.size, in: area)
        // Nothing fits in a window that is mostly covered.
        guard area.contains(names.re), area.contains(names.im) else { return }
        let covered = [names.re, names.im, coveredFrame]
        let numbers = layout.numbers(in: area, avoiding: covered) { number($0).size }
        for item in numbers { draw(number(item.text).text, in: item.frame) }
        draw(re.text, in: names.re)
        draw(im.text, in: names.im)
    }
}

#Preview {
    let viewport = FractalSet.mandelbrot.home(in: CGSize(width: 800, height: 600))
    PlaneGrid(viewport: viewport, variableName: "c")
        .background(.blue)
        .frame(width: 800, height: 600)
}
