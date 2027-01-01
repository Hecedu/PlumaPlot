//
//  ContourFinder.swift
//  PlumaPlot
//

import SwiftUI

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
    var lines: [[CGPoint]] = []
    /// The areas and shapes joined to larger ones, which look the same but are drawn much faster.
    var shading = Path()

    var isEmpty: Bool { segments.isEmpty && dots.isEmpty && areas.isEmpty && shapes.isEmpty }

    /// Whether none of it is in a part of the view. All of its pieces are small, but for the areas.
    func isEmpty(in frame: CGRect) -> Bool {
        !segments.contains { frame.contains($0.start) || frame.contains($0.end) }
            && !dots.contains(where: frame.contains)
            && !areas.contains(where: frame.intersects)
            && !shapes.contains { $0.contains(where: frame.contains) }
    }

    /// Adds everything but the lines and the shading, which are found last.
    mutating func append(_ other: Contour) {
        segments += other.segments
        dots += other.dots
        areas += other.areas
        shapes += other.shapes
    }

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
                        let distance = end.distance(to: ends[other])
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
            if line.count > 1 { lines.append(line) }
        }
        // Closed lines have no loose end to start from.
        for index in ends.indices where partners[index] == nil { follow(from: index) }
        for index in ends.indices { follow(from: index) }
    }
}

/// Finds the points in view that make an equation in x and y, or an inequality, true.
nonisolated struct ContourFinder: Equatable, Sendable {
    /// Which points around the curves to include, for an inequality.
    enum Side {
        case negative, zeroOrPositive
    }

    let relation: MathRelation
    var side: Side?
    let viewport: GraphViewport
    let size: CGSize

    /// Uses all cores.
    func contour() -> Contour {
        guard size.width > 0, size.height > 0 else { return Contour() }
        let searches = (0..<ProcessInfo.processInfo.activeProcessorCount).map { _ in
            ContourSearch(self)
        }
        var contour = searches[0].contour(sharingWorkWith: searches)
        contour.joinAreas()
        return contour
    }
}

/// Compares the two sides on a grid. Where the larger one changes, a curve passes between.
///
/// Each core has a search of its own, and takes a few rows or cells at a time.
private nonisolated struct ContourSearch: Sendable {
    private let difference: @Sendable (CGPoint) -> Double
    private let side: ContourFinder.Side?
    private let viewport: GraphViewport
    private let size: CGSize

    init(_ finder: ContourFinder) {
        difference = finder.relation.compiledDifference()
        (side, viewport, size) = (finder.side, finder.viewport, finder.size)
    }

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
    /// How much a core does before it looks for more. Some cells take much longer than others.
    private static let rowsAtOnce = 8
    private static let minimumCellsAtOnce = 32
    private static let maximumPartCount = 200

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

    private typealias Corner = (point: CGPoint, value: Double)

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
        difference(viewport.mathPoint(at: CGPoint(x: x, y: y), in: size))
    }

    func contour(sharingWorkWith searches: [Self]) -> Contour {
        var contour = Contour()
        let step = Self.cellSize
        // The odd offset avoids round numbers, where functions tend to have their special values.
        let offset = 0.3819 * step - step
        let columnCount = Int((size.width / step).rounded(.up)) + 2
        let rowCount = Int((size.height / step).rounded(.up)) + 2
        let values = concurrentMap(count: rowCount, atOnce: Self.rowsAtOnce, workers: searches) {
            search, rows in
            var values: [Double] = []
            values.reserveCapacity(rows.count * columnCount)
            for row in rows {
                for column in 0..<columnCount {
                    values.append(search.value(
                        offset + Double(column) * step, offset + Double(row) * step
                    ))
                }
            }
            return values
        }.flatMap { $0 }

        // Most cells are nowhere near a curve.
        let nearby = concurrentMap(count: rowCount - 1, atOnce: Self.rowsAtOnce, workers: searches) {
            search, rows in
            values.withUnsafeBufferPointer { values in
                var nearby: [(index: Int, isDefined: Bool)] = []
                for row in rows {
                    for column in 0..<columnCount - 1 {
                        let index = row * columnCount + column
                        let (a, b) = (values[index], values[index + 1])
                        let (c, d) = (values[index + columnCount], values[index + columnCount + 1])
                        if a > 0, b > 0, c > 0, d > 0, search.isDefined(a + b + c + d) { continue }
                        if a < 0, b < 0, c < 0, d < 0, search.isDefined(a + b + c + d) { continue }
                        nearby.append((index, [a, b, c, d].contains(where: search.isDefined)))
                    }
                }
                return nearby
            }
        }
        var isRelevant = Array(repeating: false, count: values.count)
        var relevant: [Int] = []
        for cell in nearby.joined() {
            isRelevant[cell.index] = true
            // Nothing to draw otherwise, so it shouldn't count as dense either.
            if cell.isDefined { relevant.append(cell.index) }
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
        /// Splits cells between the cores, and adds what they find. Returns those that took a closer
        /// look.
        func addCells(
            _ indices: [Int], _ add: @Sendable (Self, Cell, inout Contour) -> Bool
        ) -> [Int] {
            let cellsAtOnce = max(Self.minimumCellsAtOnce, indices.count / Self.maximumPartCount)
            let parts = concurrentMap(count: indices.count, atOnce: cellsAtOnce, workers: searches) {
                search, range in
                var contour = Contour()
                let cells = Array(indices[range])
                let split = values.withUnsafeBufferPointer { values in
                    cells.filter { index in
                        let (row, column) = index.quotientAndRemainder(dividingBy: columnCount)
                        let cell = Cell(
                            x: offset + Double(column) * step, y: offset + Double(row) * step,
                            size: step, topLeft: values[index], topRight: values[index + 1],
                            bottomLeft: values[index + columnCount],
                            bottomRight: values[index + columnCount + 1]
                        )
                        return add(search, cell, &contour)
                    }
                }
                return (contour: contour, split: split)
            }
            for part in parts { contour.append(part.contour) }
            return parts.flatMap(\.split)
        }
        guard relevant.count <= Self.maximumCellCount else {
            _ = addCells(relevant) {
                $0.addRoughly($1, to: &$2)
                return false
            }
            addStrips()
            contour.lines = contour.segments.map { [$0.start, $0.end] }
            return contour
        }
        let splitCells = addCells(relevant) { $0.add($1, depth: 0, to: &$2) }
        // The tip of a corner may reach into the next cell, between two of the grid's points.
        var neighbors: [Int] = []
        for index in splitCells {
            for neighbor in [index - columnCount, index - 1, index + 1, index + columnCount] {
                let (row, column) = neighbor.quotientAndRemainder(dividingBy: columnCount)
                guard neighbor >= 0, row < rowCount - 1, column < columnCount - 1,
                      !isRelevant[neighbor]
                else { continue }
                isRelevant[neighbor] = true
                neighbors.append(neighbor)
            }
        }
        _ = addCells(neighbors) {
            $0.split($1, depth: 0, to: &$2)
            return true
        }
        addStrips()
        addSmallShapes(values, columnCount: columnCount, offset: offset, to: &contour)
        if contour.segments.count <= Self.maximumJoinedCount {
            contour.joinSegments()
        } else {
            contour.lines = contour.segments.map { [$0.start, $0.end] }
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
            addPieces(of: corners, to: &contour)
            return false
        }
        var isBroken = false
        var crossingsByEdge = [CGPoint?](repeating: nil, count: 4)
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % 4]
            guard (corner.value < 0) != (next.value < 0) else { continue }
            if let crossing = crossing(from: corner, to: next) {
                crossingsByEdge[index] = crossing
            } else {
                isBroken = true
            }
        }
        let crossings = crossingsByEdge.compactMap { $0 }
        guard !crossings.isEmpty || isBroken && side != nil else {
            addPieces(of: corners, to: &contour)
            return false
        }

        // Curves meet or end here, or bend too much for one straight piece.
        let isFine = crossings.count == 2 && !isBroken
            && isStraight(from: crossings[0], to: crossings[1], in: cell)
        if !isFine, depth < Self.maximumDepth {
            split(cell, depth: depth, to: &contour)
            return true
        }
        addPieces(of: corners, crossings: crossingsByEdge, to: &contour)
        return false
    }

    /// Clockwise, from the top left.
    private func corners(of cell: Cell) -> [Corner] {
        let (left, top) = (cell.x, cell.y)
        let (right, bottom) = (left + cell.size, top + cell.size)
        return [
            (CGPoint(x: left, y: top), cell.topLeft), (CGPoint(x: right, y: top), cell.topRight),
            (CGPoint(x: right, y: bottom), cell.bottomRight),
            (CGPoint(x: left, y: bottom), cell.bottomLeft),
        ]
    }

    /// Adds the curves through a cell, and the part of it that belongs to the area of an inequality.
    ///
    /// - Parameter crossings: Where the curves cross each side of the cell, starting at the top. The area
    ///   ends there, or in the middle at a pole or jump, which is close enough as the cell is tiny then.
    private func addPieces(
        of corners: [Corner], crossings: [CGPoint?] = [nil, nil, nil, nil], to contour: inout Contour
    ) {
        let ends = crossings.compactMap { $0 }
        for index in stride(from: 0, to: ends.count - 1, by: 2) {
            contour.segments.append(.init(start: ends[index], end: ends[index + 1]))
        }
        guard side != nil else { return }
        var shape: [CGPoint] = []
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % 4]
            if isInside(corner.value) { shape.append(corner.point) }
            if isInside(corner.value) != isInside(next.value) {
                shape.append(crossings[index] ?? corner.point.moved(towards: next.point, by: 0.5))
            }
        }
        if shape.count > 2 { contour.shapes.append(shape) }
    }

    /// Joins the sides of a cell where the values suggest, without calculating any others.
    private func addRoughly(_ cell: Cell, to contour: inout Contour) {
        guard cell.values.allSatisfy(\.isFinite) else {
            addPieces(of: corners(of: cell), to: &contour)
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
        addPieces(of: corners(of: cell), crossings: crossingsByEdge, to: &contour)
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
    private func crossing(from start: Corner, to end: Corner) -> CGPoint? {
        var (low, high) = ((part: 0.0, value: start.value), (part: 1.0, value: end.value))
        for _ in 0..<Self.bisectionCount {
            let part = (low.part + high.part) / 2
            let middle = start.point.moved(towards: end.point, by: part)
            let value = value(middle.x, middle.y)
            guard value.isFinite else { return nil }
            if (value < 0) == (low.value < 0) { low = (part, value) } else { high = (part, value) }
        }
        guard abs(high.value - low.value) <= 0.1 * abs(end.value - start.value) else { return nil }
        return start.point.moved(towards: end.point, by: (low.part + high.part) / 2)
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
            let cellSize = Self.cellSize
            for (x, y) in [(-cellSize, -cellSize), (0, -cellSize), (-cellSize, 0), (0, 0)] {
                let (left, top) = (best.point.x + x, best.point.y + y)
                split(Cell(
                    x: left, y: top, size: cellSize,
                    topLeft: self.value(left, top), topRight: self.value(left + cellSize, top),
                    bottomLeft: self.value(left, top + cellSize),
                    bottomRight: self.value(left + cellSize, top + cellSize)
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

nonisolated extension ContourFinder {
    /// Nothing unless it is an equation in x and y or an inequality.
    init?(statement: MathStatement?, viewport: GraphViewport, size: CGSize) {
        switch statement {
        case .relation(let relation):
            self.init(relation: relation, viewport: viewport, size: size)
        case .inequality(let inequality):
            self.init(
                relation: inequality.boundary, side: inequality.sign.isStrict ? .negative : .zeroOrPositive,
                viewport: viewport, size: size
            )
        case .function, .polar, .parametric, .equation, .points, .slider, .space, nil:
            return nil
        }
    }
}

/// Keeps the latest contours, as they are needed several times for drawing, tracing and notes.
final class ContourCache {
    static let shared = ContourCache()

    private static let maximumCount = 20
    private var entries: [(finder: ContourFinder, contour: Contour)] = []

    func contour(of relation: MathRelation, viewport: GraphViewport, size: CGSize) -> Contour {
        contour(by: ContourFinder(relation: relation, viewport: viewport, size: size))
    }

    /// Waits for it if it isn't known yet.
    func contour(by finder: ContourFinder) -> Contour {
        if let contour = known(by: finder) { return contour }
        let contour = finder.contour()
        keep(contour, of: finder)
        return contour
    }

    func known(by finder: ContourFinder) -> Contour? {
        entries.last { $0.finder == finder }?.contour
    }

    func keep(_ contour: Contour, of finder: ContourFinder) {
        guard known(by: finder) == nil else { return }
        if entries.count == Self.maximumCount { entries.removeFirst() }
        entries.append((finder, contour))
    }
}
