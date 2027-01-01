//
//  SolidMesher.swift
//  PlumaPlot
//

import Foundation
import simd

/// Turns equations into surfaces, and inequalities into solids. Both are where a function of space
/// changes its sign, which is looked for on a grid that is finer close to it.
nonisolated struct SolidMesher {
    /// Along each side of the cube, before looking closer.
    private static let cellCount = 40

    private let region: SpaceRegion
    private let makeSource: @Sendable () -> Source
    private let isSolid: Bool

    /// What to look at, in units of the cube.
    private struct Source: Sendable {
        /// Zero on the surface.
        let value: SpaceFunctionClosure
        /// Whether a place is in the solid. Missing for equations, which are only on the surface.
        let isInside: (@Sendable (SpacePoint) -> Bool)?

        /// The points of the grid are at round numbers, where functions tend to have gaps, such as
        /// `sin(x)/x`. Next to those, they are as good as there.
        func sample(at place: SpacePoint) -> Sample {
            var place = place, value = value(place)
            if !value.isFinite {
                let nearby = place + SpacePoint(1.3e-7, -1.7e-7, 1.1e-7)
                let nearbyValue = self.value(nearby)
                if nearbyValue.isFinite { (place, value) = (nearby, nearbyValue) }
            }
            return Sample(value: value, isInside: isInside?(place) ?? (value < 0))
        }
    }

    init(_ equation: SpaceEquation, region: SpaceRegion) {
        self.region = region
        isSolid = false
        makeSource = {
            let value = equation.compiled()
            return Source(value: { value(region.point($0)) }, isInside: nil)
        }
    }

    init(_ inequality: SpaceInequality, region: SpaceRegion) {
        self.region = region
        isSolid = true
        makeSource = {
            let value = inequality.boundary.compiled(), isTrue = inequality.compiled()
            return Source(value: { value(region.point($0)) }, isInside: { isTrue(region.point($0)) })
        }
    }

    /// Where an equation is true in a whole part of space, such as `floor(x) = 2`.
    private init(volumeOf mesher: SolidMesher) {
        region = mesher.region
        isSolid = true
        let makeSource = mesher.makeSource
        self.makeSource = {
            let value = makeSource().value
            return Source(value: value, isInside: { value($0) == 0 })
        }
    }

    func mesh() -> SpaceMesh {
        let sources = (0..<backgroundWorkerCount).map { _ in makeSource() }
        let count = Self.cellCount, pointsPerSide = count + 1, coarseLattice = Lattice(half: count / 2)
        let planes = concurrentMap(count: pointsPerSide, workers: sources) { source, x in
            var plane: [Sample] = []
            plane.reserveCapacity(pointsPerSide * pointsPerSide)
            for y in 0..<pointsPerSide {
                for z in 0..<pointsPerSide {
                    plane.append(source.sample(at: coarseLattice.place(SIMD3(x, y, z))))
                }
            }
            return plane
        }
        let cells = concurrentMap(count: count, workers: sources) { source, x in
            var cells: [SIMD3<Int>] = [], hasVolume = false
            for y in 0..<count {
                for z in 0..<count {
                    let samples = (0..<8).map { corner in
                        planes[x + (corner & 1)][(y + (corner >> 1 & 1)) * pointsPerSide + z + (corner >> 2)]
                    }
                    if Self.mayContainSurface(corners: samples) { cells.append(SIMD3(x, y, z)) }
                    if source.isInside == nil, !hasVolume, samples.allSatisfy({ $0.value == 0 }) {
                        let middle = (SpacePoint(Double(x), Double(y), Double(z)) + 0.5) / Double(count / 2) - 1
                        hasVolume = source.value(middle) == 0
                    }
                }
            }
            return (cells: cells, hasVolume: hasVolume)
        }
        if cells.contains(where: \.hasVolume) { return SolidMesher(volumeOf: self).mesh() }

        let closeCells = cells.flatMap(\.cells)
        // Something with details everywhere would take too long.
        let parts = closeCells.count <= 16_000 ? 3 : closeCells.count <= 40_000 ? 2 : 1
        let lattice = Lattice(half: count / 2 * parts)
        let results = concurrentMap(count: closeCells.count, atOnce: 40, workers: sources) { source, range in
            var worker = Worker(source: source, lattice: lattice)
            for cell in closeCells[range] { worker.add(cell: cell &* parts, size: parts) }
            return (builder: worker.builder, dots: worker.dots)
        }
        var sides: [MeshBuilder<LatticeEdge>] = []
        if isSolid {
            let rowCount = 2 * lattice.half
            sides = concurrentMap(count: 6 * rowCount, workers: sources) { source, index in
                var worker = Worker(source: source, lattice: lattice)
                worker.addSide(index / rowCount, row: index % rowCount)
                return worker.builder
            }
        }
        let (vertices, indices) = MeshBuilder.join(results.map(\.builder) + sides)
        // Cells next to each other can find the same one.
        let dots = results.flatMap(\.dots).reduce(into: [SpacePoint]()) { dots, dot in
            if dots.count < 5000, !dots.contains(where: { distance($0, dot) < 1e-4 }) { dots.append(dot) }
        }
        return SpaceMesh(region: region, vertices: vertices, indices: indices, dots: dots, isSolid: isSolid)
    }

    private struct Sample: Sendable {
        var value: Double
        var isInside: Bool
    }

    /// Whether the function could change its sign in a cell, judging by its corners.
    private static func mayContainSurface(corners: [Sample]) -> Bool {
        var low = Double.infinity, high = -Double.infinity, undefinedCount = 0, insideCount = 0
        for sample in corners {
            if sample.isInside { insideCount += 1 }
            guard sample.value.isFinite else {
                undefinedCount += 1
                continue
            }
            low = min(low, sample.value)
            high = max(high, sample.value)
        }
        guard undefinedCount < 8 else { return false }
        if undefinedCount > 0 || insideCount % 8 != 0 { return true }
        // It would only have to go on changing as much as it does between the corners.
        return min(abs(low), abs(high)) <= high - low || low <= 0 && high >= 0
    }

    /// The points of the fine grid, from 0 to twice `half` along each axis.
    private struct Lattice: Sendable {
        let half: Int
        func place(_ index: SIMD3<Int>) -> SpacePoint {
            SpacePoint(Double(index.x), Double(index.y), Double(index.z)) / Double(half) - 1
        }
    }

    /// Between two points of the fine grid.
    private struct LatticeEdge: Hashable, Sendable {
        let start: SIMD3<Int32>
        let end: SIMD3<Int32>

        init(_ one: SIMD3<Int>, _ other: SIMD3<Int>) {
            let isOrdered = (one.x, one.y, one.z) < (other.x, other.y, other.z)
            start = SIMD3<Int32>(truncatingIfNeeded: isOrdered ? one : other)
            end = SIMD3<Int32>(truncatingIfNeeded: isOrdered ? other : one)
        }
    }

    private struct Corner {
        var index: SIMD3<Int>
        /// Moved to where the function is still defined, if it isn't at this point of the grid.
        var place: SpacePoint
        var sample: Sample
    }

    // MARK: Cells

    private struct Worker {
        let source: Source
        let lattice: Lattice
        var builder = MeshBuilder<LatticeEdge>()
        var dots: [SpacePoint] = []
        /// Where the surface isn't between two points that it could be between.
        var missing: Set<LatticeEdge> = []

        /// The six ways from one corner of a cell to the opposite one, which are tetrahedra that fill it.
        private static let paths: [[SIMD3<Int>]] = [(0, 1), (0, 2), (1, 0), (1, 2), (2, 0), (2, 1)].map {
            firstAxis, secondAxis in
            var one = SIMD3<Int>.zero
            one[firstAxis] = 1
            var two = one
            two[secondAxis] = 1
            return [.zero, one, two, SIMD3(1, 1, 1)]
        }

        mutating func add(cell: SIMD3<Int>, size: Int) {
            let side = size + 1
            var corners: [Corner] = []
            corners.reserveCapacity(side * side * side)
            for x in 0..<side {
                for y in 0..<side {
                    for z in 0..<side { corners.append(corner(at: cell &+ SIMD3(x, y, z))) }
                }
            }
            let insideCount = corners.count { $0.sample.isInside }
            if insideCount > 0, insideCount < corners.count {
                for x in 0..<size {
                    for y in 0..<size {
                        for z in 0..<size {
                            for path in Self.paths {
                                addTetrahedron(path.map { step in
                                    corners[((x + step.x) * side + y + step.y) * side + z + step.z]
                                })
                            }
                        }
                    }
                }
            }
            if source.isInside == nil { addDots(in: corners, side: side) }
        }

        private func corner(at index: SIMD3<Int>) -> Corner {
            let place = lattice.place(index)
            let sample = source.sample(at: place)
            if source.isInside != nil || sample.value.isFinite {
                return Corner(index: index, place: place, sample: sample)
            }
            // The surface would otherwise end in steps, where the function stops being defined.
            var closest = (distance: Double.infinity, place: place)
            for axis in 0..<3 {
                for step in [-1, 1] {
                    var neighbor = index
                    neighbor[axis] += step
                    guard (0...2 * lattice.half).contains(neighbor[axis]) else { continue }
                    var inside = lattice.place(neighbor), outside = place
                    guard source.value(inside).isFinite else { continue }
                    for _ in 0..<40 {
                        let middle = (inside + outside) / 2
                        if source.value(middle).isFinite { inside = middle } else { outside = middle }
                    }
                    let distance = distance(inside, place)
                    if distance < closest.distance { closest = (distance, inside) }
                }
            }
            let value = closest.distance.isFinite ? source.value(closest.place) : .nan
            return Corner(
                index: index, place: closest.place, sample: Sample(value: value, isInside: value < 0)
            )
        }

        private mutating func addTetrahedron(_ corners: [Corner]) {
            let inside = corners.filter(\.sample.isInside), outside = corners.filter { !$0.sample.isInside }
            guard !inside.isEmpty, !outside.isEmpty else { return }
            if inside.count == 2 {
                addCut(through: [
                    (inside[0], outside[0]), (inside[0], outside[1]), (inside[1], outside[1]),
                    (inside[1], outside[0]),
                ])
            } else if inside.count == 1 {
                addCut(through: outside.map { (inside[0], $0) })
            } else {
                addCut(through: inside.map { ($0, outside[0]) })
            }
        }

        private mutating func addCut(through edges: [(inside: Corner, outside: Corner)]) {
            let indices = edges.compactMap { vertex(between: $0.inside, and: $0.outside) }
            guard indices.count == edges.count else { return }
            builder.addPolygon(indices)
        }

        // MARK: Places on the surface

        private mutating func vertex(between inside: Corner, and outside: Corner) -> UInt32? {
            let edge = LatticeEdge(inside.index, outside.index)
            if let index = builder.index(for: edge) { return index }
            if missing.contains(edge) { return nil }
            guard let place = zero(between: inside, and: outside) else {
                missing.insert(edge)
                return nil
            }
            let vertex = SpaceVertex(position: SIMD3<Float>(place), normal: normal(at: place))
            return builder.index(for: edge) { vertex }
        }

        /// Missing if the function only jumps over zero, unless something is solid on one side.
        private func zero(between inside: Corner, and outside: Corner) -> SpacePoint? {
            var (low, high) = (inside.place, outside.place)
            var (lowValue, highValue) = (inside.sample.value, outside.sample.value)
            let size = abs(lowValue) + abs(highValue), smallest = min(abs(lowValue), abs(highValue))
            // Zero can go on for a while next to a solid, as in `floor(x) >= 2`.
            let isPlateau = source.isInside != nil && (lowValue == 0 || highValue == 0)
            if size.isFinite, !isPlateau, (lowValue < 0) != (highValue < 0) {
                if lowValue == 0 { return low }
                if highValue == 0 { return high }
                var lastSide = 0, last = low
                let precision = 1e-6 * distance(low, high)
                for step in 0..<40 {
                    // Follows a straight line, or halves the rest if that takes too long.
                    let part = step < 12 ? lowValue / (lowValue - highValue) : 0.5
                    let middle = low + part * (high - low)
                    let value = source.sample(at: middle).value
                    guard value.isFinite else { break }
                    let isStill = step > 0 && distance(middle, last) < precision
                    if value == 0 || isStill && abs(value) <= 1e-3 * smallest { return middle }
                    last = middle
                    if (value < 0) == (lowValue < 0) {
                        (low, lowValue) = (middle, value)
                        if lastSide == 1 { highValue /= 2 }
                        lastSide = 1
                    } else {
                        (high, highValue) = (middle, value)
                        if lastSide == -1 { lowValue /= 2 }
                        lastSide = -1
                    }
                }
                let value = source.value((low + high) / 2)
                if abs(value) <= 1e-3 * size { return (low + high) / 2 }
            }
            guard source.isInside != nil else { return nil }
            (low, high) = (inside.place, outside.place)
            for _ in 0..<30 {
                let middle = (low + high) / 2
                if source.sample(at: middle).isInside { low = middle } else { high = middle }
            }
            return low
        }

        private func normal(at place: SpacePoint) -> SIMD3<Float> {
            let step = 1e-4
            let slope = SpacePoint { axis in
                let change = step * axis.direction
                let after = source.value(place + change), before = source.value(place - change)
                if after.isFinite, before.isFinite { return after - before }
                let value = source.value(place)
                return 2 * (after.isFinite ? after - value : value - before)
            }
            return SIMD3<Float>(slope.normalized())
        }

        // MARK: Single points

        /// Finds where a function touches zero without changing its sign, such as `x^2 + y^2 + z^2`. On a
        /// line, as for `x^2 + y^2`, they are so close to each other that they look like one.
        private mutating func addDots(in corners: [Corner], side: Int) {
            let sizes = corners.map { abs($0.sample.value) }
            let signs = Set(corners.map(\.sample.value).filter { $0.isFinite && $0 != 0 }.map { $0 < 0 })
            guard signs.count == 1 else { return }
            let cellSize = Double(side - 1) / Double(lattice.half)
            for (index, corner) in corners.enumerated() where sizes[index].isFinite {
                // Starts from the lowest places around.
                let place = SIMD3(index / (side * side), index / side % side, index % side)
                let isLowest = [side * side, side, 1].enumerated().allSatisfy { axis, step in
                    (place[axis] == 0 || !(sizes[index - step] < sizes[index]))
                        && (place[axis] == side - 1 || !(sizes[index + step] < sizes[index]))
                }
                guard isLowest, let dot = dot(near: corner, within: cellSize) else { continue }
                if !dots.contains(where: { distance($0, dot) < 1e-4 }) { dots.append(dot) }
            }
        }

        private func dot(near start: Corner, within cellSize: Double) -> SpacePoint? {
            var place = start.place, value = start.sample.value
            for _ in 0..<60 where value != 0 {
                let slope = slope(of: source.value, at: place, step: 1e-6)
                let steepness = length_squared(slope)
                guard steepness > 0, steepness.isFinite else { break }
                place -= value / steepness * slope
                value = source.value(place)
                guard value.isFinite, distance(place, start.place) < cellSize else { return nil }
            }
            // It has to stay on one side of zero all around, which surfaces don't.
            let step = 0.01 * cellSize
            let around = (0..<27).map { (index: Int) -> Double in
                let side = SIMD3<Int>(index % 3, index / 3 % 3, index / 9) &- 1
                return source.value(place + step * SpacePoint(side))
            }
            let size = around.map(abs).max()!
            guard size.isFinite, abs(value) <= 1e-6 * size, place.isInCube(),
                  Set(around.filter { abs($0) > 1e-6 * size }.map { $0 < 0 }).count == 1 else { return nil }
            return place
        }

        // MARK: Sides of the cube

        /// Closes a solid where the cube cuts it off.
        mutating func addSide(_ side: Int, row: Int) {
            let axis = side / 2, first = (axis + 1) % 3, second = (axis + 2) % 3
            func corner(_ x: Int, _ y: Int) -> Corner {
                var index = SIMD3<Int>.zero
                index[axis] = side.isMultiple(of: 2) ? 0 : 2 * lattice.half
                index[first] = x
                index[second] = y
                let place = lattice.place(index)
                return Corner(index: index, place: place, sample: source.sample(at: place))
            }
            var normal = SIMD3<Float>.zero
            normal[axis] = 1
            var last = [corner(0, row), corner(0, row + 1)]
            for column in 1...2 * lattice.half {
                let next = [corner(column, row), corner(column, row + 1)]
                addFlat([last[0], next[0], next[1]], normal: normal)
                addFlat([last[0], next[1], last[1]], normal: normal)
                last = next
            }
        }

        private mutating func addFlat(_ corners: [Corner], normal: SIMD3<Float>) {
            var indices: [UInt32] = []
            for (index, corner) in corners.enumerated() {
                let next = corners[(index + 1) % 3]
                if corner.sample.isInside {
                    indices.append(builder.index(for: LatticeEdge(corner.index, corner.index)) {
                        SpaceVertex(position: SIMD3<Float>(corner.place), normal: normal)
                    })
                }
                guard corner.sample.isInside != next.sample.isInside else { continue }
                let (inside, outside) = corner.sample.isInside ? (corner, next) : (next, corner)
                guard let place = zero(between: inside, and: outside) else { continue }
                indices.append(builder.index(for: LatticeEdge(corner.index, next.index)) {
                    SpaceVertex(position: SIMD3<Float>(place), normal: normal)
                })
            }
            builder.addPolygon(indices)
        }
    }
}
