//
//  SurfaceMesher.swift
//  PlumaPlot
//

import Foundation
import simd
import Synchronization

/// Turns functions, cylindrical, spherical and parametric surfaces into triangles. They get smaller where a
/// surface bends, and are cut where it jumps or stops being defined.
///
/// Whether to split an edge only depends on that edge, so the triangles on both sides of it always do
/// the same, and there are no gaps between them.
nonisolated struct SurfaceMesher {
    /// How far the middle of an edge may be from the surface, in units of the cube. That is less than a
    /// screen point.
    private static let tolerance = 0.002
    private static let cellCount = 64
    /// How often edges get split in half: where the surface bends, before looking for a jump, and where
    /// it ends steeply.
    private static let deepestLevel = 12
    private static let breakLevel = 3
    private static let steepLevel = 6
    /// Stops splitting beyond, which only happens with functions that oscillate everywhere. Waves that
    /// can still be told apart on screen need about a million, such as those of `sin(10r^2)`.
    var largestCount = 1_500_000

    private let region: SpaceRegion
    /// Compiles the surface. Each core needs its own.
    private let makePosition: @Sendable () -> Position
    /// Of the two variables, which go from 0 to 1 here.
    private let counts: (first: Int, second: Int)
    private let inputs: (first: ClosedRange<Double>, second: ClosedRange<Double>)
    private let isParametric: Bool
    private let inputLines: [InputLines]
    /// Whether the two sides of a jump are joined.
    private let hasWalls: Bool
    /// The one that a function has values along. Only used for walls.
    private let outputAxis: SpaceAxis

    /// The place in units of the cube.
    typealias Position = @Sendable (SIMD2<Double>) -> SpacePoint

    init(_ function: SpaceFunction, region: SpaceRegion, hasWalls: Bool = false) {
        self.region = region
        self.hasWalls = hasWalls
        let axes = function.inputAxes, output = function.output
        outputAxis = output
        makePosition = {
            let value = function.compiled()
            return { place in
                // The edges of the cube, exactly.
                let unit = 2 * place - 1
                var point = SpacePoint.zero
                point[axes.first] = region.center[axes.first] + unit.x * region.radius
                point[axes.second] = region.center[axes.second] + unit.y * region.radius
                var result = SpacePoint.zero
                result[axes.first] = unit.x
                result[axes.second] = unit.y
                result[output] = (value(point) - region.center[output]) / region.radius
                return result
            }
        }
        counts = (Self.cellCount, Self.cellCount)
        inputs = (region.range(along: axes.first), region.range(along: axes.second))
        isParametric = false
        inputLines = []
    }

    init(_ function: CylindricalFunction, region: SpaceRegion) {
        self.region = region
        hasWalls = false
        outputAxis = .z
        let angles = function.angles, heights = region.range(along: .z)
        makePosition = {
            let radius = function.compiled()
            return { place in
                region.unit(CylindricalFunction.point(
                    angle: angles.value(at: place.x), height: heights.value(at: place.y), radius
                ))
            }
        }
        let turns = (angles.upperBound - angles.lowerBound) / (2 * .pi)
        counts = (Int((turns * Double(Self.cellCount)).rounded(.up)).clamped(to: 16...1280), 32)
        inputs = (angles, heights)
        isParametric = true
        inputLines = [InputLines(range: angles), InputLines(range: heights)]
    }

    init(_ function: SphericalFunction, region: SpaceRegion) {
        self.region = region
        hasWalls = false
        outputAxis = .z
        let angles = function.angles, elevations = function.elevations
        makePosition = {
            let distance = function.compiled()
            return { place in
                region.unit(SphericalFunction.point(
                    angle: angles.value(at: place.x), elevation: elevations.value(at: place.y), distance
                ))
            }
        }
        /// As many for each part of a circle.
        func count(_ range: ClosedRange<Double>) -> Int {
            let turns = (range.upperBound - range.lowerBound) / (2 * .pi)
            return Int((turns * Double(Self.cellCount)).rounded(.up)).clamped(to: 16...1280)
        }
        counts = (count(angles), count(elevations))
        inputs = (angles, elevations)
        isParametric = true
        inputLines = [InputLines(range: angles), InputLines(range: elevations)]
    }

    init(_ surface: SpaceSurface, region: SpaceRegion) {
        self.region = region
        hasWalls = false
        outputAxis = .z
        let first = surface.firstInputs, second = surface.secondInputs
        makePosition = {
            let point = surface.compiled()
            return { region.unit(point(first.value(at: $0.x), second.value(at: $0.y))) }
        }
        counts = (Self.cellCount, Self.cellCount)
        inputs = (first, second)
        isParametric = true
        inputLines = [InputLines(range: first), InputLines(range: second)]
    }

    // MARK: Triangles

    fileprivate struct Corner {
        /// The two variables, from 0 to 1.
        var place: SIMD2<Double>
        var point: SpacePoint
        var isDefined: Bool { point.isFinite }
    }

    fileprivate struct Triangle {
        var corners: (Corner, Corner, Corner)
        subscript(index: Int) -> Corner {
            switch index % 3 {
            case 0: corners.0
            case 1: corners.1
            default: corners.2
            }
        }
    }

    private enum Edge {
        case smooth
        /// Where to split it.
        case split(Corner)
        /// The last places before a jump or the end of the surface, on the side of each corner that is
        /// defined.
        case broken(Corner?, Corner?)
        case undefined
    }

    private struct Chunk {
        var open: [Triangle] = []
        var done: [Triangle] = []
    }

    func mesh() -> SpaceMesh {
        let workers = (0..<backgroundWorkerCount).map { _ in Worker(mesher: self, position: makePosition()) }
        // The lines of the grid stay clear of round numbers, where functions tend to jump or bend.
        func places(_ count: Int) -> [Double] {
            (0...count).map { $0 == 0 ? 0 : $0 == count ? 1 : (Double($0) + 0.1937) / Double(count) }
        }
        let columns = places(counts.first), rows = places(counts.second)
        var chunks = concurrentMap(count: counts.first, workers: workers) { worker, column in
            let sides = [columns[column], columns[column + 1]].map { x in
                rows.map { worker.corner(SIMD2(x, $0)) }
            }
            var chunk = Chunk()
            for row in 0..<rows.count - 1 {
                let (a, b) = (sides[0][row], sides[1][row])
                let (c, d) = (sides[1][row + 1], sides[0][row + 1])
                // Alternating, so that waves look the same along both diagonals.
                chunk.open += (row + column).isMultiple(of: 2)
                    ? [Triangle(corners: (a, b, c)), Triangle(corners: (a, c, d))]
                    : [Triangle(corners: (a, b, d)), Triangle(corners: (b, c, d))]
            }
            return chunk
        }
        for level in 0..<Self.deepestLevel {
            let count = Atomic(0)
            let refined = concurrentMap(count: chunks.count, workers: workers) { [chunks] worker, index in
                // The rest wouldn't be used.
                if count.load(ordering: .relaxed) > largestCount { return Chunk() }
                let chunk = worker.refine(chunks[index], level: level)
                count.wrappingAdd(chunk.open.count + chunk.done.count, ordering: .relaxed)
                return chunk
            }
            if count.load(ordering: .relaxed) > largestCount { break }
            chunks = refined
            if chunks.allSatisfy(\.open.isEmpty) { break }
        }
        let builders = concurrentMap(count: chunks.count, workers: workers) { [chunks] worker, index in
            var surface = MeshBuilder<SIMD2<Double>>(), walls = MeshBuilder<SpacePoint>()
            for triangle in chunks[index].done + chunks[index].open {
                worker.add(triangle, to: &surface, walls: &walls)
            }
            return (surface: surface, walls: walls)
        }
        let surface = MeshBuilder.join(builders.map(\.surface)), walls = MeshBuilder.join(builders.map(\.walls))
        let start = UInt32(surface.vertices.count)
        return SpaceMesh(
            region: region, vertices: surface.vertices + walls.vertices,
            indices: surface.indices + walls.indices.map { start + $0 }, wallIndexCount: walls.indices.count,
            inputLines: inputLines
        )
    }

    /// What each core does, with its own copy of the function.
    private struct Worker: Sendable {
        let mesher: SurfaceMesher
        let position: Position

        func corner(_ place: SIMD2<Double>) -> Corner { Corner(place: place, point: position(place)) }

        // MARK: Splitting

        func refine(_ chunk: Chunk, level: Int) -> Chunk {
            var result = Chunk(done: chunk.done)
            for triangle in chunk.open {
                let middles = (0..<3).map { index -> Corner? in
                    if case .split(let middle) = edge(triangle[index], triangle[index + 1], level: level) {
                        return middle
                    }
                    return nil
                }
                switch middles.count(where: { $0 != nil }) {
                case 0:
                    result.done.append(triangle)
                case 3:
                    let (d, e, f) = (middles[0]!, middles[1]!, middles[2]!)
                    result.open += [
                        Triangle(corners: (triangle[0], d, f)), Triangle(corners: (d, triangle[1], e)),
                        Triangle(corners: (f, e, triangle[2])), Triangle(corners: (d, e, f)),
                    ]
                case 1:
                    let index = middles.firstIndex { $0 != nil }!, middle = middles[index]!
                    result.open += [
                        Triangle(corners: (triangle[index], middle, triangle[index + 2])),
                        Triangle(corners: (middle, triangle[index + 1], triangle[index + 2])),
                    ]
                default:
                    // Both split edges meet at one corner.
                    let index = middles.firstIndex { $0 == nil }!
                    let (a, b, c) = (triangle[index], triangle[index + 1], triangle[index + 2])
                    let (d, e) = (middles[(index + 1) % 3]!, middles[(index + 2) % 3]!)
                    result.open += [
                        Triangle(corners: (a, b, d)), Triangle(corners: (a, d, e)),
                        Triangle(corners: (e, d, c)),
                    ]
                }
            }
            return result
        }

        /// - Parameter level: How often it was split already. Missing if it can't be split any more.
        private func edge(_ a: Corner, _ b: Corner, level: Int?) -> Edge {
            let middle = corner((a.place + b.place) / 2)
            let defined = [a, b, middle].filter(\.isDefined).map(\.point)
            guard let (low, high) = defined.bounds else { return .undefined }

            var error = defined.count == 3 ? distance(middle.point, (a.point + b.point) / 2) : 0
            if defined.count == 3, error <= SurfaceMesher.tolerance {
                // The middle of two steps is as high as that of a slope. The same place in both directions.
                let part = (a.place.x, a.place.y) < (b.place.x, b.place.y) ? 0.3819 : 0.6181
                let other = position(a.place + part * (b.place - a.place))
                if other.isFinite { error = max(error, distance(other, a.point + part * (b.point - a.point))) }
                if error <= SurfaceMesher.tolerance { error = max(error, errorAtRoundNumbers(between: a, and: b)) }
            }
            let size = a.isDefined && b.isDefined ? distance(a.point, b.point) : 0
            // Nothing of it can be in the cube, or in a triangle that it is the longest edge of.
            let margin = 1 + 2 * error + (mesher.isParametric ? size : 0)
            if low.max() > margin || high.min() < -margin {
                return a.isDefined && b.isDefined ? .smooth : findBreak(between: a, and: b)
            }

            if defined.count == 3 {
                if error <= SurfaceMesher.tolerance {
                    // A large piece could still bend into the cube somewhere else.
                    guard mesher.isParametric, size > 0.5, level != nil else { return .smooth }
                    return .split(middle)
                }
                guard let level else { return findBreak(between: a, and: b) }
                if level < SurfaceMesher.breakLevel { return .split(middle) }
            } else if let level, level < SurfaceMesher.breakLevel {
                return .split(middle)
            }
            let broken = findBreak(between: a, and: b)
            guard let level else { return broken }
            guard case .broken(let first, let second) = broken else {
                if case .undefined = broken { return broken }
                return defined.count == 3 ? .split(middle) : .smooth
            }
            // Only cuts it where the parts next to the break are straight.
            let isStraight = zip([a, b], [first, second]).allSatisfy { corner, end in
                guard let end, corner.isDefined else { return true }
                let middle = position((corner.place + end.place) / 2)
                return distance(middle, (corner.point + end.point) / 2) <= SurfaceMesher.tolerance
                    || !middle.isInCube(margin: 0.1) || !middle.isFinite
            }
            return isStraight || level >= SurfaceMesher.steepLevel ? broken : .split(middle)
        }

        /// How far an edge is from the surface where one of the variables is a round number. Ridges that are
        /// thinner than the edge is long tend to be there, such as that of `exp(-(20x)^2)`.
        private func errorAtRoundNumbers(between a: Corner, and b: Corner) -> Double {
            let change = b.place - a.place
            func error(_ range: ClosedRange<Double>, _ start: Double, _ change: Double) -> Double {
                guard change != 0 else { return 0 }
                let (one, other) = (range.value(at: start), range.value(at: start + change))
                guard let number = Self.roundestNumber(between: min(one, other), and: max(one, other))
                else { return 0 }
                // Next to it, as the function can be something else in this one place.
                let place = (number - range.lowerBound) / (range.upperBound - range.lowerBound) + 1e-7
                let part = (place - start) / change
                guard part > 0, part < 1 else { return 0 }
                let point = position(a.place + part * (b.place - a.place))
                return point.isFinite ? distance(point, a.point + part * (b.point - a.point)) : 0
            }
            return max(
                error(mesher.inputs.first, a.place.x, change.x), error(mesher.inputs.second, a.place.y, change.y)
            )
        }

        /// The one with the fewest digits. Missing if there is none with a few.
        private static func roundestNumber(between low: Double, and high: Double) -> Double? {
            if low <= 0, high >= 0 { return 0 }
            guard high > low else { return nil }
            var step = pow(10, log10(high - low).rounded(.up))
            for _ in 0..<2 {
                let number = (low / step).rounded(.up) * step
                if number <= high { return number }
                step /= 10
            }
            return nil
        }

        /// Looks for a jump or the end of the surface between two places.
        private func findBreak(between a: Corner, and b: Corner) -> Edge {
            // The same result in both directions.
            if (a.place.x, a.place.y) > (b.place.x, b.place.y) {
                guard case .broken(let first, let second) = findBreak(between: b, and: a) else {
                    return a.isDefined ? .smooth : .undefined
                }
                return .broken(second, first)
            }
            guard a.isDefined || b.isDefined else { return .undefined }
            guard a.isDefined, b.isDefined else {
                let (inside, outside) = a.isDefined ? (a, b) : (b, a)
                let end = end(from: inside, to: outside, of: inside)
                return a.isDefined ? .broken(end, nil) : .broken(nil, end)
            }
            var (low, high) = (a, b)
            for _ in 0..<45 {
                let middle = corner((low.place + high.place) / 2)
                if middle.place == low.place || middle.place == high.place { break }
                guard middle.isDefined else {
                    (low, high) = (end(from: low, to: middle, of: a), end(from: high, to: middle, of: b))
                    // The surface may go on after a gap, or only miss a single point.
                    let gap = (high.place - low.place).max()
                    return gap < 1e-9 && distance(low.point, high.point) < 1e-3 ? .smooth : .broken(low, high)
                }
                if distance(low.point, middle.point) > distance(middle.point, high.point) {
                    high = middle
                } else {
                    low = middle
                }
            }
            if distance(low.point, high.point) < 1e-3 { return .smooth }
            (low, high) = (beside(low, towards: a), beside(high, towards: b))
            return distance(low.point, high.point) < 1e-3 ? .smooth : .broken(low, high)
        }

        /// The last place where the surface is defined, on one side of a break.
        private func end(from inside: Corner, to outside: Corner, of side: Corner) -> Corner {
            var (inside, outside) = (inside, outside)
            for _ in 0..<50 {
                let middle = corner((inside.place + outside.place) / 2)
                if middle.isDefined { inside = middle } else { outside = middle }
            }
            return beside(inside, towards: side)
        }

        /// The place at a break that belongs to the side of a corner. Right on the break, a function can have
        /// a value of neither side, such as `sign(0)`, and rounding can lead to the other side of a pole.
        private func beside(_ end: Corner, towards side: Corner) -> Corner {
            let reach = distance(end.place, side.place)
            guard reach > 0 else { return end }
            func place(after step: Double) -> Corner {
                corner(end.place + min(step / reach, 1) * (side.place - end.place))
            }
            // Too close to the break to see the difference.
            let near = place(after: 1e-9), far = place(after: 1e-6)
            guard near.isDefined, far.isDefined else { return end }
            let rest = end.point - near.point, trend = near.point - far.point
            if length(rest) < 1e-3 { return end }
            // Goes on towards a pole.
            let goesOn = dot(rest, trend) > 0 && length(rest) <= 10 * length(trend)
            return goesOn ? end : near
        }

        // MARK: Results

        func add(
            _ triangle: Triangle, to builder: inout MeshBuilder<SIMD2<Double>>,
            walls: inout MeshBuilder<SpacePoint>
        ) {
            let edges = (0..<3).map { edge(triangle[$0], triangle[$0 + 1], level: nil) }
            let isJoined = edges.map { if case .smooth = $0 { true } else { false } }
            let cuts = edges.map { edge -> (Corner?, Corner?) in
                if case .broken(let first, let second) = edge { (first, second) } else { (nil, nil) }
            }
            /// Where the edge to the next corner, or from the last one, is cut on the side of a corner.
            func cut(after index: Int) -> Corner? { cuts[index % 3].0 }
            func cut(before index: Int) -> Corner? { cuts[(index + 2) % 3].1 }

            var polygons: [[Corner?]] = []
            switch isJoined.count(where: \.self) {
            case 3:
                polygons = [[triangle[0], triangle[1], triangle[2]]]
            case 2:
                let index = isJoined.firstIndex(of: false)!
                polygons = [
                    [triangle[index], cut(after: index), triangle[index + 2]],
                    [cut(before: index + 1), triangle[index + 1], triangle[index + 2]],
                ]
            case 1:
                let index = isJoined.firstIndex(of: true)!
                polygons = [
                    [triangle[index], triangle[index + 1], cut(after: index + 1), cut(before: index)],
                    [triangle[index + 2], cut(after: index + 2), cut(before: index + 2)],
                ]
            default:
                polygons = (0..<3).map { [triangle[$0], cut(after: $0), cut(before: $0)] }
            }
            for polygon in polygons {
                let corners = polygon.compactMap(\.self).filter(\.isDefined)
                guard corners.count >= 3 else { continue }
                // Where several breaks meet, a small piece can have corners on both sides of one.
                if polygons.count > 1, corners.indices.contains(where: { index in
                    jumps(between: corners[index], and: corners[(index + 1) % corners.count])
                }) { continue }
                let indices = corners.map { corner in
                    builder.index(for: corner.place) { vertex(at: corner) }
                }
                builder.addPolygon(indices)
            }
            if mesher.hasWalls { addWalls(at: cuts, of: triangle, to: &walls) }
        }

        /// Joins the two sides of a jump that goes through a triangle.
        /// - Parameter cuts: Of each edge, both sides where it is cut.
        private func addWalls(
            at cuts: [(Corner?, Corner?)], of triangle: Triangle, to walls: inout MeshBuilder<SpacePoint>
        ) {
            let steps = cuts.enumerated().compactMap { index, cut -> (index: Int, from: SpacePoint, to: SpacePoint)? in
                guard let first = cut.0, let second = cut.1,
                      isStep(first, second, between: triangle[index], and: triangle[index + 1]) else { return nil }
                return (index, first.point, second.point)
            }
            func add(_ corners: [SpacePoint]) {
                // Without a normal, they are lit as the flat pieces they are.
                walls.addPolygon(corners.map { corner in
                    walls.index(for: corner) { SpaceVertex(position: SIMD3<Float>(corner), normal: .zero) }
                })
            }
            let brokenCount = cuts.count { $0.0 != nil || $0.1 != nil }
            guard steps.count == brokenCount else { return }
            switch steps.count {
            case 1:
                // It ends at the other corner.
                add([steps[0].from, steps[0].to, triangle[steps[0].index + 2].point])
            case 2:
                add([steps[0].from, steps[0].to, steps[1].from, steps[1].to])
            case 3:
                // Three parts at different heights meet in the middle.
                let middle = steps.reduce(SpacePoint.zero) { $0 + $1.from } / 3
                let output = mesher.outputAxis
                for step in steps {
                    var (low, high) = (middle, middle)
                    low[output] = step.from[output]
                    high[output] = step.to[output]
                    add([step.from, step.to, high, low])
                }
            default: break
            }
        }

        /// Whether the surface goes on right behind a break, at another height. Not if it is on its way to a
        /// pole there. If only one side is in view, it stays open, the same as at the edge of the cube.
        private func isStep(_ first: Corner, _ second: Corner, between a: Corner, and b: Corner) -> Bool {
            guard distance(first.place, second.place) < 1e-8,
                  first.point.isInCube(margin: 1e-6), second.point.isInCube(margin: 1e-6) else { return false }
            // The last value at the edge of the cube can be a step up, such as `floor(5)`, with nothing behind it.
            guard (0..<2).allSatisfy({ axis in
                let (one, other) = (first.place[axis], second.place[axis])
                return one == other || ![one, other].contains { $0 <= 0 || $0 >= 1 }
            }) else { return false }
            let height = distance(first.point, second.point)
            return zip([first, second], [a, b]).allSatisfy { end, side in
                let reach = distance(end.place, side.place)
                guard reach > 0 else { return true }
                let before = position(end.place + min(1e-6 / reach, 1) * (side.place - end.place))
                return before.isFinite && distance(before, end.point) < 0.01 * height
            }
        }

        /// Whether the surface jumps between two places, by enough to see it.
        private func jumps(between a: Corner, and b: Corner) -> Bool {
            guard distance(a.point, b.point) > 0.005,
                  case .broken(let first?, let second?) = findBreak(between: a, and: b) else { return false }
            // Straight lines next to a round break go across it and back, which is no wall.
            let jump = second.point - first.point
            guard dot(b.point - a.point, jump) > length_squared(jump) / 2 else { return false }
            let low = simd_min(first.point, second.point), high = simd_max(first.point, second.point)
            // Next to a pole, all of it can be out of view.
            return low.max() <= 1 && high.min() >= -1
        }

        private func vertex(at corner: Corner) -> SpaceVertex {
            var normal = SpacePoint.zero
            // Out of view, it doesn't matter.
            if corner.point.isInCube(margin: 1) {
                normal = cross(change(at: corner, along: SIMD2(1, 0)), change(at: corner, along: SIMD2(0, 1)))
                    .normalized(longerThan: 1e-9)
            }
            var vertex = SpaceVertex(
                // Next to a pole, it can be too far away for single precision.
                position: SIMD3<Float>(simd_clamp(
                    corner.point, SpacePoint(repeating: -1e9), SpacePoint(repeating: 1e9)
                )),
                normal: SIMD3<Float>(normal)
            )
            if !mesher.inputLines.isEmpty {
                vertex.inputs = SIMD2(
                    Float(mesher.inputLines[0].position(of: mesher.inputs.first.value(at: corner.place.x))),
                    Float(mesher.inputLines[1].position(of: mesher.inputs.second.value(at: corner.place.y)))
                )
            }
            return vertex
        }

        /// The direction the surface goes in when one variable changes.
        private func change(at corner: Corner, along axis: SIMD2<Double>) -> SpacePoint {
            func change(_ step: Double) -> SpacePoint {
                let before = corner.point - position(corner.place - step * axis)
                let after = position(corner.place + step * axis) - corner.point
                guard before.isFinite else { return after }
                guard after.isFinite else { return before }
                // One of them may go across a jump.
                let (one, other) = (length(before), length(after))
                if one > 4 * other { return after }
                if other > 4 * one { return before }
                return before + after
            }
            let step = 1e-4
            var result = change(step)
            // Much of a parametric surface can be out of view.
            let size = length(result)
            if size > 0.01, size.isFinite { result = change(step * 0.002 / size) }
            return result.normalized(longerThan: 1e-15)
        }
    }
}
