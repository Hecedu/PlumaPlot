//
//  SpaceAnalyzer.swift
//  PlumaPlot
//

import Foundation
import simd

/// Answers questions about what is on the 3D graph, like `CurveAnalyzer` and `EquationSearch` for the
/// 2D graph.
nonisolated struct SpaceAnalyzer {
    let region: SpaceRegion
    /// Screen points per math unit.
    let scale: Double

    static let sameSurfaces = "These surfaces are the same in view"
    static let partialOverlap = "These surfaces overlap for part of the view"
    static let meeting = "These surfaces meet along the line on the graph"
    static let noCrossing = "These surfaces don’t cross in view"
    static let twoParametric = "Intersections of parametric surfaces can only be found with functions, "
        + "equations, and cylindrical and spherical surfaces"

    func formatted(_ value: Double) -> String { CurveAnalyzer.formatted(value, scale: scale) }

    private func point(_ place: SpacePoint, note: String? = nil) -> SearchPoint {
        let precision = 1e-12 * length(place)
        // Adding zero turns -0 into 0.
        let place = SpacePoint { place[$0].zeroed(below: precision) } + 0
        return SearchPoint(x: place.x, y: place.y, z: place.z, note: note)
    }

    // MARK: Value

    /// - Parameter inputs: As many as the statement has variables. An equation is searched at x and y.
    func value(of statement: SpaceStatement, at inputs: [Double]) -> SearchOutcome {
        let place: SpacePoint, note: String?
        switch statement {
        case .function(let function):
            (place, note) = (function.point(inputs[0], inputs[1], function.compiled()), nil)
        case .cylindrical(let function):
            let radius = function.compiled()
            place = CylindricalFunction.point(angle: inputs[0], height: inputs[1], radius)
            note = "r = \(formatted(radius(SpacePoint(inputs[0], inputs[1], 0))))"
        case .spherical(let function):
            let distance = function.compiled()
            place = SphericalFunction.point(angle: inputs[0], elevation: inputs[1], distance)
            note = "ρ = \(formatted(distance(SpacePoint(inputs[0], inputs[1], 0))))"
        case .curve(let curve): (place, note) = (curve.compiled()(inputs[0]), nil)
        case .surface(let surface): (place, note) = (surface.compiled()(inputs[0], inputs[1]), nil)
        case .equation(let equation): return points(on: equation, x: inputs[0], y: inputs[1])
        case .points, .inequality: return SearchOutcome()
        }
        guard inputs.allSatisfy(\.isFinite), place.isFinite else { return .undefined }
        return SearchOutcome(points: [point(place, note: note)])
    }

    /// Every z in view.
    private func points(on equation: SpaceEquation, x: Double, y: Double) -> SearchOutcome {
        guard x.isFinite, y.isFinite else { return .undefined }
        let solutions = heights(of: ImplicitSurface(equation), x: x, y: y)
        return SearchOutcome(
            solutions.values.map { SearchPoint(x: x + 0, y: y + 0, z: $0) }, of: solutions,
            ifNone: "No point in view at x = \(formatted(x)), y = \(formatted(y))"
        )
    }

    private func heights(of implicit: ImplicitSurface, x: Double, y: Double) -> EquationSolver.Solutions {
        EquationSolver.zeros(
            of: { implicit.difference(SpacePoint(x, y, $0)) },
            magnitude: { implicit.magnitude(SpacePoint(x, y, $0)) },
            in: region.range(along: .z), sampleCount: 2000
        )
    }

    // MARK: Z intercepts

    func zIntercepts(of statement: SpaceStatement) -> SearchOutcome {
        let implicit: ImplicitSurface
        switch statement {
        case .function(let function) where function.output == .z:
            // Beyond the view as well.
            let place = function.point(0, 0, function.compiled())
            guard place.isFinite else {
                return SearchOutcome(message: "No Z intercept. Undefined at x = 0, y = 0")
            }
            return SearchOutcome(points: [point(place)])
        case .function(let function): implicit = ImplicitSurface(function)
        case .equation(let equation): implicit = ImplicitSurface(equation)
        case .cylindrical, .spherical, .curve, .surface: return .onlyValueInSpace
        case .points, .inequality: return SearchOutcome()
        }
        let solutions = heights(of: implicit, x: 0, y: 0)
        guard solutions.values.isEmpty else {
            return SearchOutcome(points: solutions.values.map { SearchPoint(x: 0, y: 0, z: $0) })
        }
        return SearchOutcome(
            message: solutions.isEmpty ? "No Z intercept in view" : "This surface runs along the Z axis"
        )
    }

    // MARK: Max and min

    /// The highest or lowest points in view, or those in a range of both variables, whether they are in
    /// view or not.
    func extrema(
        _ extremum: Extremum, of function: SpaceFunction,
        in ranges: (first: ClosedRange<Double>, second: ClosedRange<Double>)? = nil
    ) -> SearchOutcome {
        let sign = extremum.sign, axes = function.inputAxes, output = function.output
        let heights = (0..<backgroundWorkerCount).map { _ -> SurfacePeakFinder.Height in
            let value = function.compiled()
            return { place in
                var point = SpacePoint.zero
                point[axes.first] = place.x
                point[axes.second] = place.y
                return sign * value(point)
            }
        }
        func finder(span: Double) -> SurfacePeakFinder {
            SurfacePeakFinder(
                first: ranges?.first ?? region.range(along: axes.first),
                second: ranges?.second ?? region.range(along: axes.second),
                isClosed: ranges != nil, span: span, heights: heights
            )
        }
        var span = 2 * region.radius, search = finder(span: span)
        let samples = search.samples.filter { !$0.height.isNaN && search.contains($0.place) }
        guard let furthest = samples.max(by: { $0.height < $1.height }) else {
            return SearchOutcome(message: ranges == nil ? "This surface isn’t in view" : "Undefined in this range")
        }
        let bounds = region.range(along: output).expanded(by: 0.5 / scale)
        func isInView(_ height: Double) -> Bool { bounds.contains(sign * height) }
        if ranges == nil {
            guard samples.contains(where: { isInView($0.height) }) else {
                return SearchOutcome(message: "This surface isn’t in view")
            }
        } else {
            let spread = search.typicalSpread, size = abs(furthest.height)
            span = spread > 1e-9 * size ? spread : max(size, 1e-9)
            search = finder(span: span)
        }
        if search.isConstant {
            return SearchOutcome(
                message: "Flat at \(output.name) = \(formatted(sign * furthest.height + 0))"
            )
        }

        let limit = ranges == nil ? max(sign * bounds.lowerBound, sign * bounds.upperBound) : .infinity
        let found = search.peaks(upTo: limit)
        let peaks = found.filter {
            !$0.isAtBreak && search.contains($0.place) && (ranges != nil || isInView($0.height))
        }
        let best = peaks.map(\.height).max() ?? -.infinity
        let highest = max(furthest.height, ranges == nil ? -.infinity : found.map(\.height).max() ?? -.infinity)
        let isFurther = highest > best + 1e-6 * span
        let direction = switch (output, extremum) {
        case (.z, .maximum): "higher"
        case (.z, .minimum): "lower"
        case (_, .maximum): "to a higher \(output.name)"
        case (_, .minimum): "to a lower \(output.name)"
        }
        let highestPeaks = ranges != nil && isFurther ? [] : search.highest(of: peaks)
        let points = highestPeaks.map { peak -> SearchPoint in
            // A steep surface's end can't be computed any closer to the plane than this.
            let precision = (peak.isAtDomainEdge ? 1e-6 : 1e-12) * span
            let height = sign * peak.height.zeroed(below: precision)
            return point(
                function.point(peak.place.x, peak.place.y) { _ in height },
                note: peak.isHole ? CurveAnalyzer.holeNote : peak.isFlat ? CurveAnalyzer.flatNote : nil
            )
        }
        if search.isRapid() {
            return SearchOutcome(points: points, message: ranges == nil
                ? CurveAnalyzer.rapidInView : CurveAnalyzer.rapidInRange)
        }
        guard isFurther else { return SearchOutcome(points: points) }
        guard ranges == nil else {
            return SearchOutcome(message: "No \(extremum.rawValue) found. Goes \(direction) at a break")
        }
        let isAtEdge = !isInView(furthest.height) || search.isAtEdge(furthest)
        return .extrema(extremum, at: points, butGoing: direction, isAtEdge: isAtEdge)
    }

    // MARK: Intersections

    /// - Parameter meshes: Those of both, which may still be for another part of space.
    func intersections(
        of first: SpaceStatement, and second: SpaceStatement, meshes: (first: SpaceMesh?, second: SpaceMesh?)
    ) -> SearchOutcome {
        switch (first, second) {
        case (.curve(let first), .curve(let second)):
            return intersections(of: first, and: second)
        case (.curve(let curve), let surface), (let surface, .curve(let curve)):
            guard let implicit = ImplicitSurface(surface) else {
                return SearchOutcome(message: Self.twoParametric)
            }
            return intersections(of: curve, and: implicit)
        default:
            break
        }
        guard first != second else { return SearchOutcome(message: Self.sameSurfaces) }
        // Follows the triangles of one to where the other is.
        if case .surface = second {
            guard ImplicitSurface(first) != nil else { return SearchOutcome(message: Self.twoParametric) }
            return intersections(of: second, on: meshes.second, and: first, on: meshes.first)
        }
        return intersections(of: first, on: meshes.first, and: second, on: meshes.second)
    }

    private func intersections(
        of statement: SpaceStatement, on mesh: SpaceMesh?, and other: SpaceStatement, on otherMesh: SpaceMesh?
    ) -> SearchOutcome {
        // The meshes will be there in a moment.
        guard let mesh, let implicit = ImplicitSurface(other) else { return SearchOutcome() }
        let shared = sharedPart(of: mesh, on: implicit)
        if shared > 0.05 {
            let isSame = shared == 1 && otherMesh.flatMap { otherMesh in
                ImplicitSurface(statement).map { sharedPart(of: otherMesh, on: $0) == 1 }
            } ?? false
            return SearchOutcome(message: isSame ? Self.sameSurfaces : Self.partialOverlap)
        }
        let lines = lines(on: mesh, where: other)
        return SearchOutcome(message: lines.isEmpty ? Self.noCrossing : Self.meeting, lines: lines)
    }

    /// How many of a mesh's corners are on another surface as well, from 0 to 1.
    private func sharedPart(of mesh: SpaceMesh, on implicit: ImplicitSurface) -> Double {
        guard !mesh.vertices.isEmpty else { return 0 }
        let step = 1e-4 * mesh.region.radius
        let places = stride(from: 0, to: mesh.vertices.count, by: max(1, mesh.vertices.count / 400))
            .map(mesh.place(ofVertex:))
        let sharedCount = places.count { place in
            let difference = implicit.difference(place)
            guard difference.isFinite else { return false }
            let slope = length(implicit.slope(at: place, step: step))
            // Corners are in single precision.
            return abs(difference) <= 2e-5 * mesh.region.radius * slope || difference == 0
        }
        return Double(sharedCount) / Double(places.count)
    }

    private func lines(on mesh: SpaceMesh, where other: SpaceStatement) -> [[SpacePoint]] {
        let workers = (0..<backgroundWorkerCount).compactMap { _ in ImplicitSurface(other) }
        let differences = concurrentMap(count: mesh.vertices.count, atOnce: 3000, workers: workers) {
            implicit, range in
            range.map { implicit.difference(mesh.place(ofVertex: $0)) }
        }.flatMap(\.self)
        let implicit = workers[0]
        /// Where the sign changes between two corners, unless it is at a pole or jump.
        func crossing(_ first: Int, _ second: Int) -> SpacePoint? {
            let place = lastInside(
                from: mesh.place(ofVertex: second), to: mesh.place(ofVertex: first), steps: 30,
                middle: { ($0 + $1) / 2 },
                isInside: { (implicit.difference($0) < 0) != (differences[first] < 0) }
            )
            let size = abs(differences[first]) + abs(differences[second])
            return abs(implicit.difference(place)) <= 1e-3 * size ? place : nil
        }
        var lines: [[SpacePoint]] = []
        // A function doesn't have the values that its walls go through.
        for index in stride(from: 0, to: mesh.indices.count - mesh.wallIndexCount, by: 3) {
            let corners = (0..<3).map { Int(mesh.indices[index + $0]) }
            let values = corners.map { differences[$0] }
            guard values.allSatisfy(\.isFinite) else { continue }
            let negativeCount = values.count { $0 < 0 }
            guard negativeCount == 1 || negativeCount == 2 else { continue }
            // The corner that is on its own.
            let single = values.firstIndex { ($0 < 0) == (negativeCount == 1) }!
            guard let start = crossing(corners[single], corners[(single + 1) % 3]),
                  let end = crossing(corners[single], corners[(single + 2) % 3]), start != end
            else { continue }
            lines.append([start, end])
        }
        return lines
    }

    private func intersections(of curve: SpaceCurve, and implicit: ImplicitSurface) -> SearchOutcome {
        let place = curve.compiled()
        let solutions = EquationSolver.zeros(
            of: { implicit.difference(place($0)) }, magnitude: { implicit.magnitude(place($0)) },
            in: curve.inputs, sampleCount: 20_000
        )
        let points = distinct(solutions.values.map(place).filter(region.contains))
        if solutions.ranges.contains(where: { region.contains(place(($0.lowerBound + $0.upperBound) / 2)) }) {
            return SearchOutcome(points: points, message: "The curve runs along the surface for a part")
        }
        return .intersections(at: points)
    }

    private func intersections(of first: SpaceCurve, and second: SpaceCurve) -> SearchOutcome {
        guard first != second else { return SearchOutcome(message: CurveAnalyzer.sameCurves) }
        let curves = [first, second].map { curve in
            SpaceCurveSampler(curve: curve, region: region).lines().flatMap { zip($0, $0.dropFirst()) }
        }
        let places = (first.compiled(), second.compiled())
        if isShared(curves[0], of: places.0, by: curves[1], of: places.1) {
            return SearchOutcome(message: CurveAnalyzer.partialOverlap)
        }
        var found: [SpacePoint] = []
        for (start, end) in curves[0] {
            let middle = (start.point + end.point) / 2, radius = distance(start.point, end.point) / 2
            for (otherStart, otherEnd) in curves[1] {
                let otherMiddle = (otherStart.point + otherEnd.point) / 2
                let reach = radius + distance(otherStart.point, otherEnd.point) / 2 + 0.005
                guard distance_squared(middle, otherMiddle) < reach * reach else { continue }
                guard let place = meetingPlace(
                    of: places.0, near: (start.input + end.input) / 2,
                    and: places.1, near: (otherStart.input + otherEnd.input) / 2
                ), region.contains(place), distance(region.unit(place), middle) <= 2 * reach else { continue }
                found.append(place)
            }
        }
        return .intersections(at: distinct(found))
    }

    /// Whether a part of one curve runs along the other.
    private func isShared(
        _ pieces: [(SpaceCurveSample, SpaceCurveSample)], of place: (Double) -> SpacePoint,
        by others: [(SpaceCurveSample, SpaceCurveSample)], of otherPlace: (Double) -> SpacePoint
    ) -> Bool {
        let count = 64
        guard !pieces.isEmpty, !others.isEmpty else { return false }
        let sharedCount = (0..<count).count { index in
            let (start, end) = pieces[index * pieces.count / count]
            let part = (Double(index) * 0.618034).truncatingRemainder(dividingBy: 1)
            let point = place(start.input + part * (end.input - start.input)), unit = region.unit(point)
            func gap(_ piece: (SpaceCurveSample, SpaceCurveSample)) -> (distance: Double, input: Double) {
                let change = piece.1.point - piece.0.point, size = length_squared(change)
                let part = size > 0 ? (dot(unit - piece.0.point, change) / size).clamped(to: 0...1) : 0
                return (
                    distance(unit, piece.0.point + part * change),
                    piece.0.input + part * (piece.1.input - piece.0.input)
                )
            }
            let closest = others.map(gap).min { $0.distance < $1.distance }!
            guard closest.distance < 0.005 else { return false }
            var input = closest.input
            for _ in 0..<10 {
                let speed = speed(of: otherPlace, at: input)
                let change = dot(point - otherPlace(input), speed) / length_squared(speed)
                guard change.isFinite else { break }
                input += change
            }
            return distance(otherPlace(input), point) <= 1e-8 * region.radius
        }
        return sharedCount > 3
    }

    /// Moves along both curves to where they are the closest. Nothing if they don't meet there.
    private func meetingPlace(
        of first: (Double) -> SpacePoint, near firstStart: Double,
        and second: (Double) -> SpacePoint, near secondStart: Double
    ) -> SpacePoint? {
        var (firstInput, secondInput) = (firstStart, secondStart)
        for _ in 0..<40 {
            let gap = first(firstInput) - second(secondInput)
            // Finds the closest places as if both curves were straight, going on at these speeds.
            let (a, b) = (speed(of: first, at: firstInput), speed(of: second, at: secondInput))
            let (aa, bb, ab) = (dot(a, a), dot(b, b), dot(a, b))
            let determinant = aa * bb - ab * ab
            guard gap.isFinite, determinant.isFinite, determinant > 1e-12 * aa * bb else { return nil }
            let (ga, gb) = (dot(gap, a), dot(gap, b))
            let firstChange = (-ga * bb + gb * ab) / determinant
            let secondChange = (gb * aa - ga * ab) / determinant
            firstInput += firstChange
            secondInput += secondChange
            if abs(firstChange) <= 1e-14 * max(1, abs(firstInput)),
               abs(secondChange) <= 1e-14 * max(1, abs(secondInput)) { break }
        }
        let place = first(firstInput)
        return distance(place, second(secondInput)) <= 1e-8 * region.radius ? place : nil
    }

    /// How fast a place on a curve moves, and where to.
    private func speed(of place: (Double) -> SpacePoint, at input: Double) -> SpacePoint {
        let step = 1e-6 * max(1, abs(input))
        return (place(input + step) - place(input - step)) / (2 * step)
    }

    /// In order, without those that are the same but for rounding.
    private func distinct(_ places: [SpacePoint]) -> [SearchPoint] {
        let tolerance = 1e-6 * region.radius
        return places.reduce(into: [SpacePoint]()) { result, place in
            if !result.contains(where: { distance($0, place) < tolerance }) { result.append(place) }
        }
        .map { place in
            point(SpacePoint { place[$0].zeroed(below: 1e-10 * region.radius) })
        }
        .sorted { ($0.x, $0.y, $0.z ?? 0) < ($1.x, $1.y, $1.z ?? 0) }
    }
}

/// A surface as something that is zero on it, and has another sign on each side.
private nonisolated struct ImplicitSurface: Sendable {
    let difference: SpaceFunctionClosure
    /// The size of the numbers behind it, which limits its precision.
    let magnitude: SpaceFunctionClosure

    init(_ equation: SpaceEquation) {
        difference = equation.compiled()
        magnitude = equation.compiledMagnitude()
    }

    init(_ function: SpaceFunction) {
        let value = function.compiled(), axis = function.output
        difference = { value($0) - $0[axis] }
        magnitude = { max(abs(value($0)), abs($0[axis])) }
    }

    init(_ function: CylindricalFunction) {
        let radius = function.compiled(), angles = function.angles
        difference = { place in
            let distance = place.radius, angle = atan2(place.y, place.x)
            var closest = Double.nan
            // It can go around several times, and negative numbers are on the opposite side.
            var halfTurns = ((angles.lowerBound - angle) / .pi - 1e-9).rounded(.up)
            while angle + halfTurns * .pi <= angles.upperBound + 1e-9 {
                let sign = halfTurns.truncatingRemainder(dividingBy: 2) == 0 ? 1.0 : -1
                let value = radius(SpacePoint(angle + halfTurns * .pi, place.z, 0)) - sign * distance
                if closest.isNaN || abs(value) < abs(closest) { closest = value }
                halfTurns += 1
            }
            return closest
        }
        magnitude = { max($0.radius, 1e-300) }
    }

    init(_ function: SphericalFunction) {
        let distance = function.compiled(), angles = function.angles, elevations = function.elevations
        difference = { place in
            let size = length(place), angle = atan2(place.y, place.x), elevation = place.elevation
            var closest = Double.nan
            /// For all turns that lead to the same direction.
            func compare(_ angle: Double, _ elevation: Double, sign: Double) {
                var elevation = Self.first(elevation, in: elevations)
                while elevation <= elevations.upperBound + 1e-9 {
                    var angle = Self.first(angle, in: angles)
                    while angle <= angles.upperBound + 1e-9 {
                        let value = sign * distance(SpacePoint(angle, elevation, 0)) - size
                        if closest.isNaN || abs(value) < abs(closest) { closest = value }
                        angle += 2 * .pi
                    }
                    elevation += 2 * .pi
                }
            }
            compare(angle, elevation, sign: 1)
            // Negative numbers are on the opposite side.
            compare(angle + .pi, -elevation, sign: -1)
            // A condition can let it go on past the top, and down on the other side.
            compare(angle + .pi, .pi - elevation, sign: 1)
            compare(angle, .pi + elevation, sign: -1)
            return closest
        }
        magnitude = { max(length($0), 1e-300) }
    }

    /// The first angle in a range that points in the same direction as another one.
    private static func first(_ angle: Double, in range: ClosedRange<Double>) -> Double {
        angle + ((range.lowerBound - angle) / (2 * .pi) - 1e-9).rounded(.up) * 2 * .pi
    }

    /// Nothing for a parametric surface, whose variables would have to be found first.
    init?(_ statement: SpaceStatement) {
        switch statement {
        case .function(let function): self.init(function)
        case .cylindrical(let function): self.init(function)
        case .spherical(let function): self.init(function)
        case .equation(let equation): self.init(equation)
        case .curve, .surface, .points, .inequality: return nil
        }
    }

    func slope(at place: SpacePoint, step: Double) -> SpacePoint {
        let slope = PlumaPlot.slope(of: difference, at: place, step: step)
        return SpacePoint { slope[$0].isFinite ? slope[$0] : 0 }
    }
}

nonisolated extension SearchOutcome {
    static let onlyValueInSpace = SearchOutcome(
        message: "Curves, and parametric, cylindrical and spherical surfaces, can only be searched with "
            + "Value and Intersection"
    )
}
