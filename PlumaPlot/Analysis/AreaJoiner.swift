//
//  AreaJoiner.swift
//  PlumaPlot
//

import SwiftUI

nonisolated extension Contour {
    /// The pieces are joined in bands of this height, so that the cores can share the work.
    private static let bandHeight = 32.0

    /// Joins the areas and shapes for drawing. Uses all cores.
    mutating func joinAreas() {
        guard !areas.isEmpty || !shapes.isEmpty else { return }
        var bands: [Int: (areas: [Int], shapes: [Int])] = [:]
        func band(_ top: Double) -> Int { Int((top / Self.bandHeight).rounded(.down)) }
        for (index, area) in areas.enumerated() {
            bands[band(area.minY), default: ([], [])].areas.append(index)
        }
        for (index, shape) in shapes.enumerated() {
            guard let top = shape.min(by: { $0.y < $1.y })?.y else { continue }
            bands[band(top), default: ([], [])].shapes.append(index)
        }

        let parts = bands.sorted { $0.key < $1.key }.map(\.value)
        let workers: [Void] = Array(repeating: (), count: ProcessInfo.processInfo.activeProcessorCount)
        let outlines = areas.withUnsafeBufferPointer { areas in
            shapes.withUnsafeBufferPointer { shapes in
                parts.withUnsafeBufferPointer { parts in
                    // Only read, and only until all cores are done.
                    nonisolated(unsafe) let (areas, shapes, parts) = (areas, shapes, parts)
                    return concurrentMap(count: parts.count, workers: workers) { _, index in
                        var joiner = AreaJoiner()
                        for area in parts[index].areas { joiner.add(areas[area]) }
                        for shape in parts[index].shapes { joiner.add(shapes[shape]) }
                        return joiner.outlines()
                    }
                }
            }
        }
        shading = Path { path in
            for outline in outlines.joined() {
                path.addLines(outline)
                path.closeSubpath()
            }
        }
    }
}

/// Finds the outlines of pieces that lie next to each other.
///
/// All pieces go around clockwise, so two neighbors pass the side between them in opposite directions.
/// Leaving out such pairs doesn't change what is filled, even where pieces overlap.
private nonisolated struct AreaJoiner {
    /// Rounded, so that corners in the same place are equal.
    private struct Corner: Hashable {
        static let precision = 256.0

        let x: Int32
        let y: Int32

        init(_ point: CGPoint) {
            x = Int32((point.x * Self.precision).rounded())
            y = Int32((point.y * Self.precision).rounded())
        }

        var point: CGPoint {
            CGPoint(x: Double(x) / Self.precision, y: Double(y) / Self.precision)
        }
    }

    private struct Side: Hashable {
        let start: Corner
        let end: Corner
    }

    /// How often each side is passed, without those also passed the other way.
    private var sides: [Side: Int] = [:]

    /// Adds a strip of cells, with a corner at each of them, where others may have theirs.
    mutating func add(_ strip: CGRect) {
        let count = max(1, Int((strip.width / strip.height).rounded()))
        let xs = (0...count).map { strip.minX + strip.width * Double($0) / Double(count) }
        add(xs.map { CGPoint(x: $0, y: strip.minY) }
            + xs.reversed().map { CGPoint(x: $0, y: strip.maxY) })
    }

    mutating func add(_ shape: [CGPoint]) {
        guard let last = shape.last else { return }
        var start = Corner(last)
        for point in shape {
            let end = Corner(point)
            defer { start = end }
            guard start != end else { continue }
            let opposite = Side(start: end, end: start)
            if let count = sides[opposite] {
                sides[opposite] = count > 1 ? count - 1 : nil
            } else {
                sides[Side(start: start, end: end), default: 0] += 1
            }
        }
    }

    /// As many sides start at each corner as end there, so following them always leads back.
    func outlines() -> [[CGPoint]] {
        var ends: [Corner: [Corner]] = [:]
        for (side, count) in sides {
            for _ in 0..<count { ends[side.start, default: []].append(side.end) }
        }
        var outlines: [[CGPoint]] = []
        for start in Array(ends.keys) {
            while ends[start] != nil {
                var corners: [Corner] = []
                var corner = start
                while let end = ends[corner]?.popLast() {
                    if ends[corner]?.isEmpty == true { ends[corner] = nil }
                    corners.append(corner)
                    corner = end
                }
                let outline = Self.withoutStraightCorners(corners)
                if outline.count > 2 { outlines.append(outline) }
            }
        }
        return outlines
    }

    /// Leaves out the corners along level and upright sides, where cells met.
    private static func withoutStraightCorners(_ corners: [Corner]) -> [CGPoint] {
        var outline: [CGPoint] = []
        guard var previous = corners.last else { return outline }
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % corners.count]
            let isUpright = previous.x == corner.x && corner.x == next.x
            let isLevel = previous.y == corner.y && corner.y == next.y
            if !isUpright && !isLevel { outline.append(corner.point) }
            previous = corner
        }
        return outline
    }
}
