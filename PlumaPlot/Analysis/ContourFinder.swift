//
//  ContourFinder.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// The graph of an equation in x and y or of an inequality, in screen coordinates.
nonisolated struct Contour {
    struct Segment {
        let start: CGPoint
        let end: CGPoint
    }

    /// Short pieces of the curves, in no particular order.
    var segments: [Segment] = []
    /// Single points that make the equation true, like the one of `x^2 + y^2 = 0`.
    var dots: [CGPoint] = []
    /// Where every point makes it true, as in `floor(x) = floor(y)` or `x > y`.
    var areas: [CGRect] = []
    /// More of the areas, along their edges.
    var shapes: [[CGPoint]] = []
    /// The segments joined to longer lines.
    var outlines: [[CGPoint]] = []

    var isEmpty: Bool { segments.isEmpty && dots.isEmpty && areas.isEmpty && shapes.isEmpty }

    /// Joins the segments that end where another starts, so that dashes run on across them.
    mutating func joinSegments() {
        struct Place: Hashable {
            let column: Int
            let row: Int
        }
        let tolerance = 0.1
        // Two for each segment, so flipping the last bit of an index leads to the other end.
        let ends = segments.flatMap { [$0.start, $0.end] }
        func place(_ point: CGPoint) -> Place {
            Place(
                column: Int((point.x / tolerance).rounded(.down)),
                row: Int((point.y / tolerance).rounded(.down))
            )
        }
        let endsByPlace = Dictionary(grouping: ends.indices) { place(ends[$0]) }
        var partners = [Int?](repeating: nil, count: ends.count)
        for (index, end) in ends.enumerated() where partners[index] == nil {
            let center = place(end)
            var closest: (index: Int, distance: Double)?
            for column in center.column - 1...center.column + 1 {
                for row in center.row - 1...center.row + 1 {
                    for other in endsByPlace[Place(column: column, row: row)] ?? []
                    where other / 2 != index / 2 && partners[other] == nil {
                        let distance = hypot(ends[other].x - end.x, ends[other].y - end.y)
                        if distance <= closest?.distance ?? tolerance {
                            closest = (other, distance)
                        }
                    }
                }
            }
            guard let closest else { continue }
            partners[index] = closest.index
            partners[closest.index] = index
        }

        var isUsed = Array(repeating: false, count: segments.count)
        func follow(from start: Int) {
            var line = [ends[start]]
            var next: Int? = start
            while let index = next, !isUsed[index / 2] {
                isUsed[index / 2] = true
                line.append(ends[index ^ 1])
                next = partners[index ^ 1]
            }
            if line.count > 1 { outlines.append(line) }
        }
        // Closed lines have no loose end to start from.
        for index in ends.indices where partners[index] == nil { follow(from: index) }
        for index in ends.indices { follow(from: index) }
    }
}

/// Finds the points in view that make an equation in x and y, or an inequality, true.
///
/// Compares the two sides on a grid. Where the larger one changes, a curve passes between.
nonisolated struct ContourFinder {
    /// Which points around the curves to include, for an inequality.
    enum Side {
        case negative, zeroOrPositive
    }

    let relation: MathRelation
    var side: Side?
    let viewport: GraphViewport
    let size: CGSize

    private static let maximumJoinedCount = 10_000
    private static let cellSize = 4.0
    /// Cells are halved up to this often, down to half a point.
    private static let maximumDepth = 3
    /// Where a curve ends, as steep ones like `y = sqrt(x)` would stop too early otherwise.
    private static let maximumTipDepth = 8
    private static let bisectionCount = 16
    /// How far a curve may be from its straight pieces, in points.
    private static let tolerance = 0.1
    private static let maximumDotCount = 100
    /// With more cells to look into, the curves are too dense to make out anyway.
    private static let maximumCellCount = 12_000

    /// A square with the values in its corners.
    private struct Cell {
        let x: Double
        let y: Double
        let size: Double
        var topLeft: Double
        var topRight: Double
        var bottomLeft: Double
        var bottomRight: Double

        var values: [Double] { [topLeft, topRight, bottomLeft, bottomRight] }
    }

    private func isInside(_ value: Double) -> Bool {
        switch side {
        case .negative: value < 0
        case .zeroOrPositive: value >= 0
        case nil: false
        }
    }

    /// Infinite values are still larger than others, even if there is no curve near them.
    private func isDefined(_ value: Double) -> Bool {
        side == nil ? value.isFinite : !value.isNaN
    }

    private func value(_ x: Double, _ y: Double) -> Double {
        let point = viewport.mathPoint(at: CGPoint(x: x, y: y), in: size)
        return relation.difference(at: point)
    }

    func contour() -> Contour {
        guard size.width > 0, size.height > 0 else { return Contour() }
        var contour = Contour()
        let step = Self.cellSize
        // The odd offset avoids round numbers, where functions tend to have their special values.
        let offset = 0.3819 * step - step
        let columnCount = Int((size.width / step).rounded(.up)) + 2
        let rowCount = Int((size.height / step).rounded(.up)) + 2
        var values: [Double] = []
        values.reserveCapacity(columnCount * rowCount)
        for row in 0..<rowCount {
            for column in 0..<columnCount {
                values.append(value(offset + Double(column) * step, offset + Double(row) * step))
            }
        }

        func cell(_ index: Int) -> Cell {
            let (row, column) = index.quotientAndRemainder(dividingBy: columnCount)
            return Cell(
                x: offset + Double(column) * step, y: offset + Double(row) * step, size: step,
                topLeft: values[index], topRight: values[index + 1],
                bottomLeft: values[index + columnCount],
                bottomRight: values[index + columnCount + 1]
            )
        }

        // Most cells are nowhere near a curve.
        var isRelevant = Array(repeating: false, count: values.count)
        var relevant: [Int] = []
        for row in 0..<rowCount - 1 {
            for column in 0..<columnCount - 1 {
                let index = row * columnCount + column
                let (a, b) = (values[index], values[index + 1])
                let (c, d) = (values[index + columnCount], values[index + columnCount + 1])
                if a > 0, b > 0, c > 0, d > 0, isDefined(a + b + c + d) { continue }
                if a < 0, b < 0, c < 0, d < 0, isDefined(a + b + c + d) { continue }
                isRelevant[index] = true
                // Nothing to draw, so it shouldn't count as dense either.
                guard isDefined(a) || isDefined(b) || isDefined(c) || isDefined(d) else { continue }
                relevant.append(index)
            }
        }
        /// Everything away from the curves, one strip for each row.
        func addStrips() {
            guard side != nil else { return }
            for row in 0..<rowCount - 1 {
                var start: Int?
                for column in 0..<columnCount {
                    let index = row * columnCount + column
                    let isFull = column < columnCount - 1 && !isRelevant[index]
                        && isInside(values[index])
                    if isFull {
                        start = start ?? column
                    } else if let first = start {
                        contour.areas.append(CGRect(
                            x: offset + Double(first) * step, y: offset + Double(row) * step,
                            width: Double(column - first) * step, height: step
                        ))
                        start = nil
                    }
                }
            }
        }
        guard relevant.count <= Self.maximumCellCount else {
            for index in relevant { addRoughly(cell(index), to: &contour) }
            addStrips()
            contour.outlines = contour.segments.map { [$0.start, $0.end] }
            return contour
        }
        for index in relevant {
            guard add(cell(index), depth: 0, to: &contour) else { continue }
            // The tip of a corner may reach into the next cell, between two of the grid's points.
            for neighbor in [index - columnCount, index - 1, index + 1, index + columnCount] {
                let (row, column) = neighbor.quotientAndRemainder(dividingBy: columnCount)
                guard neighbor >= 0, row < rowCount - 1, column < columnCount - 1,
                      !isRelevant[neighbor]
                else { continue }
                isRelevant[neighbor] = true
                split(cell(neighbor), depth: 0, to: &contour)
            }
        }
        addStrips()
        addSmallShapes(values, columnCount: columnCount, offset: offset, to: &contour)
        if contour.segments.count <= Self.maximumJoinedCount {
            contour.joinSegments()
        } else {
            contour.outlines = contour.segments.map { [$0.start, $0.end] }
        }
        return contour
    }

    // MARK: Curves

    /// Returns whether it took a closer look than the corners of the cell.
    @discardableResult
    private func add(_ cell: Cell, depth: Int, to contour: inout Contour) -> Bool {
        let values = cell.values
        let definedCount = values.count(where: isDefined)
        guard definedCount > 0 else { return false }
        let zeroCount = values.count { $0 == 0 }
        if zeroCount == 4, side == nil || isInside(0) {
            contour.areas.append(CGRect(x: cell.x, y: cell.y, width: cell.size, height: cell.size))
            return false
        }
        // The end of an area, or of where the equation is defined, goes through this cell.
        let isTip = definedCount < 4 && values.contains { $0 < 0 } && values.contains { $0 > 0 }
        if definedCount < 4 || zeroCount > 0,
           depth < (isTip ? Self.maximumTipDepth : Self.maximumDepth) {
            split(cell, depth: depth, to: &contour)
            return true
        }
        let corners = corners(of: cell)
        guard definedCount == 4 else {
            fill(corners, to: &contour)
            return false
        }
        var isBroken = false
        var crossingsByEdge = [CGPoint?](repeating: nil, count: 4)
        var crossings: [CGPoint] = []
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % 4]
            guard (corner.1 < 0) != (next.1 < 0) else { continue }
            if let crossing = crossing(from: corner, to: next) {
                crossings.append(crossing)
                crossingsByEdge[index] = crossing
            } else {
                isBroken = true
            }
        }
        guard !crossings.isEmpty || isBroken && side != nil else {
            fill(corners, to: &contour)
            return false
        }

        // Curves meet or end here, or bend too much for one straight piece.
        let isFine = crossings.count == 2 && !isBroken
            && isStraight(from: crossings[0], to: crossings[1], in: cell)
        if !isFine, depth < Self.maximumDepth {
            split(cell, depth: depth, to: &contour)
            return true
        }
        fill(corners, crossings: crossingsByEdge, to: &contour)
        for index in stride(from: 0, to: crossings.count - 1, by: 2) {
            contour.segments.append(.init(start: crossings[index], end: crossings[index + 1]))
        }
        return false
    }

    /// Clockwise, from the top left.
    private func corners(of cell: Cell) -> [(CGPoint, Double)] {
        let (left, top) = (cell.x, cell.y)
        let (right, bottom) = (left + cell.size, top + cell.size)
        return [
            (CGPoint(x: left, y: top), cell.topLeft), (CGPoint(x: right, y: top), cell.topRight),
            (CGPoint(x: right, y: bottom), cell.bottomRight),
            (CGPoint(x: left, y: bottom), cell.bottomLeft),
        ]
    }

    /// Adds the part of a cell that belongs to the area of an inequality.
    ///
    /// - Parameter crossings: Where the area ends on each side of the cell, starting at the top.
    ///   The middle is close enough for a pole or jump, as the cell is tiny then.
    private func fill(
        _ corners: [(CGPoint, Double)], crossings: [CGPoint?] = [nil, nil, nil, nil],
        to contour: inout Contour
    ) {
        guard side != nil else { return }
        var shape: [CGPoint] = []
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % 4]
            if isInside(corner.1) { shape.append(corner.0) }
            if isInside(corner.1) != isInside(next.1) {
                shape.append(crossings[index] ?? CGPoint(
                    x: (corner.0.x + next.0.x) / 2, y: (corner.0.y + next.0.y) / 2
                ))
            }
        }
        if shape.count > 2 { contour.shapes.append(shape) }
    }

    /// Joins the sides of a cell where the values suggest, without calculating any others.
    private func addRoughly(_ cell: Cell, to contour: inout Contour) {
        guard cell.values.allSatisfy(\.isFinite) else {
            fill(corners(of: cell), to: &contour)
            return
        }
        let (x, y, size) = (cell.x, cell.y, cell.size)
        func part(_ start: Double, _ end: Double) -> Double? {
            (start < 0) == (end < 0) ? nil : size * start / (start - end)
        }
        let crossingsByEdge = [
            part(cell.topLeft, cell.topRight).map { CGPoint(x: x + $0, y: y) },
            part(cell.topRight, cell.bottomRight).map { CGPoint(x: x + size, y: y + $0) },
            part(cell.bottomLeft, cell.bottomRight).map { CGPoint(x: x + $0, y: y + size) },
            part(cell.topLeft, cell.bottomLeft).map { CGPoint(x: x, y: y + $0) },
        ]
        fill(corners(of: cell), crossings: crossingsByEdge, to: &contour)
        let crossings = crossingsByEdge.compactMap { $0 }
        for index in stride(from: 0, to: crossings.count - 1, by: 2) {
            contour.segments.append(.init(start: crossings[index], end: crossings[index + 1]))
        }
    }

    private func split(_ cell: Cell, depth: Int, to contour: inout Contour) {
        let half = cell.size / 2
        let (x, y) = (cell.x + half, cell.y + half)
        let top = value(x, cell.y), bottom = value(x, cell.y + cell.size)
        let left = value(cell.x, y), right = value(cell.x + cell.size, y)
        let center = value(x, y)
        let parts = [
            Cell(x: cell.x, y: cell.y, size: half, topLeft: cell.topLeft, topRight: top,
                 bottomLeft: left, bottomRight: center),
            Cell(x: x, y: cell.y, size: half, topLeft: top, topRight: cell.topRight,
                 bottomLeft: center, bottomRight: right),
            Cell(x: cell.x, y: y, size: half, topLeft: left, topRight: center,
                 bottomLeft: cell.bottomLeft, bottomRight: bottom),
            Cell(x: x, y: y, size: half, topLeft: center, topRight: right,
                 bottomLeft: bottom, bottomRight: cell.bottomRight),
        ]
        for part in parts { add(part, depth: depth + 1, to: &contour) }
    }

    /// Where the difference is zero between two points. Nothing if it jumps over zero instead, or
    /// has a pole there.
    private func crossing(from start: (CGPoint, Double), to end: (CGPoint, Double)) -> CGPoint? {
        func point(_ part: Double) -> CGPoint {
            CGPoint(
                x: start.0.x + part * (end.0.x - start.0.x),
                y: start.0.y + part * (end.0.y - start.0.y)
            )
        }
        var (low, high) = ((part: 0.0, value: start.1), (part: 1.0, value: end.1))
        for _ in 0..<Self.bisectionCount {
            let part = (low.part + high.part) / 2
            let middle = point(part)
            let value = value(middle.x, middle.y)
            guard value.isFinite else { return nil }
            if (value < 0) == (low.value < 0) { low = (part, value) } else { high = (part, value) }
        }
        guard abs(high.value - low.value) <= 0.1 * abs(end.1 - start.1) else { return nil }
        return point((low.part + high.part) / 2)
    }

    private func isStraight(from start: CGPoint, to end: CGPoint, in cell: Cell) -> Bool {
        let error = abs(value((start.x + end.x) / 2, (start.y + end.y) / 2))
        // How much the difference changes over a point.
        let across = max(abs(cell.topRight - cell.topLeft), abs(cell.bottomRight - cell.bottomLeft))
        let down = max(abs(cell.bottomLeft - cell.topLeft), abs(cell.bottomRight - cell.topRight))
        return error <= Self.tolerance * max(across, down) / cell.size
    }

    // MARK: Shapes that fit between the grid's points

    /// Finds single points, and closed curves that are tiny when seen from afar. The two sides are
    /// closest there.
    private func addSmallShapes(
        _ values: [Double], columnCount: Int, offset: Double, to contour: inout Contour
    ) {
        let rowCount = values.count / columnCount
        var count = 0
        for row in 1..<rowCount - 1 {
            for column in 1..<columnCount - 1 {
                let index = row * columnCount + column
                let center = values[index]
                let size = abs(center)
                // Comparing with the neighbors in a row first rules out most of them.
                guard center.isFinite, size < abs(values[index - 1]), size <= abs(values[index + 1])
                else { continue }
                let others = [
                    index - columnCount - 1, index - columnCount, index - columnCount + 1,
                    index - 1, index + 1,
                    index + columnCount - 1, index + columnCount, index + columnCount + 1,
                ].map { values[$0] }
                guard others.allSatisfy({
                    $0.isFinite && ($0 < 0) == (center < 0) && abs($0) >= size
                }) else { continue }
                guard count < Self.maximumDotCount else { return }
                count += 1
                addSmallShape(
                    near: CGPoint(
                        x: offset + Double(column) * Self.cellSize,
                        y: offset + Double(row) * Self.cellSize
                    ),
                    value: center, scale: others.map(abs).max()!, to: &contour
                )
            }
        }
    }

    private func addSmallShape(
        near start: CGPoint, value: Double, scale: Double, to contour: inout Contour
    ) {
        let isNegative = value < 0
        var best = (point: start, value: value)
        var step = Self.cellSize / 2
        for _ in 0..<200 where step > 1e-9 {
            let next = [(step, 0), (-step, 0), (0, step), (0, -step)]
                .map { dx, dy in
                    let point = CGPoint(x: best.point.x + dx, y: best.point.y + dy)
                    return (point: point, value: self.value(point.x, point.y))
                }
                .filter { $0.value.isFinite }
                .min { (isNegative ? -$0.value : $0.value) < (isNegative ? -$1.value : $1.value) }
            if let next, abs(next.value) < abs(best.value) || (next.value < 0) != isNegative {
                best = next
                if (best.value < 0) != isNegative { break }
            } else {
                step /= 2
            }
        }

        if (best.value < 0) != isNegative {
            // There is a curve around this point.
            let countBefore = contour.segments.count
            let half = Self.cellSize
            for (x, y) in [(-half, -half), (0, -half), (-half, 0), (0, 0)] {
                let (left, top) = (best.point.x + x, best.point.y + y)
                split(Cell(
                    x: left, y: top, size: half,
                    topLeft: self.value(left, top), topRight: self.value(left + half, top),
                    bottomLeft: self.value(left, top + half),
                    bottomRight: self.value(left + half, top + half)
                ), depth: 0, to: &contour)
            }
            let isMissing = contour.segments.count == countBefore
            if isMissing, side == nil || isInside(best.value) { contour.dots.append(best.point) }
        } else if abs(best.value) <= 1e-12 * scale,
                  side == nil || side == .zeroOrPositive && isNegative {
            contour.dots.append(best.point)
        }
    }
}

/// Keeps the latest contours, as they are needed several times for drawing, tracing and notes.
final class ContourCache {
    static let shared = ContourCache()

    private struct Entry {
        let relation: MathRelation
        let side: ContourFinder.Side?
        let viewport: GraphViewport
        let size: CGSize
        let contour: Contour
    }

    private static let maximumCount = 20
    private var entries: [Entry] = []

    func contour(of inequality: MathInequality, viewport: GraphViewport, size: CGSize) -> Contour {
        contour(
            of: inequality.boundary, side: inequality.isStrict ? .negative : .zeroOrPositive,
            viewport: viewport, size: size
        )
    }

    func contour(
        of relation: MathRelation, side: ContourFinder.Side? = nil, viewport: GraphViewport,
        size: CGSize
    ) -> Contour {
        if let entry = entries.last(where: {
            $0.viewport == viewport && $0.size == size && $0.side == side && $0.relation == relation
        }) {
            return entry.contour
        }
        let contour = ContourFinder(
            relation: relation, side: side, viewport: viewport, size: size
        ).contour()
        if entries.count == Self.maximumCount { entries.removeFirst() }
        entries.append(Entry(
            relation: relation, side: side, viewport: viewport, size: size, contour: contour
        ))
        return contour
    }
}
