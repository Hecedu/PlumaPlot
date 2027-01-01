//
//  SpaceTracer.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation
import simd

/// A curve, point or surface held with the mouse.
struct SpaceTrace {
    enum Target {
        case curve, surface
        /// Stays where it is.
        case point(SpacePoint)
    }

    let functionID: PlottedFunction.ID
    let target: Target
    var pointer: CGPoint
    /// Where it was last, as the pointer can leave a surface.
    var last: SpaceTracedPoint?
}

struct SpaceTracedPoint {
    var point: SpacePoint
    /// The variables of a curve or surface, or cylindrical or spherical coordinates.
    var inputs: [(name: String, value: Double)] = []
}

/// Finds what is under the pointer, and follows it. Like `CurveTracer` for the 2D graph.
struct SpaceTracer {
    let projection: SpaceProjection
    let meshes: [PlottedFunction.ID: SpaceMesh]

    /// Grabs the closest curve or point, or else the surface under the pointer.
    ///
    /// - Parameter includesSurfaces: They fill most of the view, so they aren't always meant.
    func grab(
        at location: CGPoint, in functions: [PlottedFunction], includesSurfaces: Bool
    ) -> SpaceTrace? {
        let reach = CurveTracer.grabWidth / 2
        var closest: (distance: Double, unit: SpacePoint, trace: SpaceTrace)?
        for function in functions where function.isVisible {
            if case .space(.curve) = function.statement, let mesh = meshes[function.id],
               let piece = closestPiece(on: mesh, to: location),
               piece.distance <= closest?.distance ?? reach {
                closest = (piece.distance, piece.unit, SpaceTrace(
                    functionID: function.id, target: .curve, pointer: location
                ))
            }
            for point in function.spacePoints + dots(of: function) {
                let unit = projection.region.unit(point)
                guard unit.isInCube(margin: 1e-6) else { continue }
                let place = projection.project(unit: unit).point
                let radius = function.thickness + 3
                let distance = max(0, place.distance(to: location) - radius)
                guard distance <= closest?.distance ?? (reach - 5) else { continue }
                closest = (distance, unit, SpaceTrace(
                    functionID: function.id, target: .point(point), pointer: location
                ))
            }
        }
        if let closest, !isHidden(closest.unit, in: functions) { return started(closest.trace, in: functions) }
        guard includesSurfaces else { return nil }
        let ray = projection.ray(at: location)
        let hits = functions.filter { $0.isVisible && $0.isTraceableSurface }.compactMap { function in
            hit(function, by: ray).map { (id: function.id, distance: $0.distance) }
        }
        return hits.min { $0.distance < $1.distance }.flatMap { hit in
            started(SpaceTrace(functionID: hit.id, target: .surface, pointer: location), in: functions)
        }
    }

    private func started(_ trace: SpaceTrace, in functions: [PlottedFunction]) -> SpaceTrace {
        var trace = trace
        trace.last = point(for: trace, in: functions)
        return trace
    }

    /// Whether a surface is in front of a place.
    private func isHidden(_ unit: SpacePoint, in functions: [PlottedFunction]) -> Bool {
        let ray = projection.ray(through: unit), distance = distance(ray.start, unit)
        return functions.contains { function in
            guard function.isVisible, meshes[function.id]?.isSolid == false else { return false }
            return hit(function, by: ray).map { $0.distance < distance - 0.03 } ?? false
        }
    }

    private func dots(of function: PlottedFunction) -> [SpacePoint] {
        meshes[function.id].map { mesh in mesh.dots.map(mesh.region.point) } ?? []
    }

    /// In units of the cube that is shown, even if the mesh is still for another one.
    private func hit(_ function: PlottedFunction, by ray: SpaceRay) -> SpaceHit? {
        guard let mesh = meshes[function.id], !mesh.indices.isEmpty else { return nil }
        let start = mesh.region.unit(projection.region.point(ray.start))
        guard let hit = mesh.hit(by: SpaceRay(start: start, direction: ray.direction)) else { return nil }
        let distance = hit.distance * mesh.region.radius / projection.region.radius
        let point = ray.point(at: distance)
        guard point.isInCube(margin: 1e-3) else { return nil }
        return SpaceHit(distance: distance, point: point, inputs: hit.inputs)
    }

    // MARK: Following

    /// The point closest to the pointer. Nothing if the function is gone.
    func point(for trace: SpaceTrace, in functions: [PlottedFunction]) -> SpaceTracedPoint? {
        guard let function = functions.first(where: { $0.id == trace.functionID }), function.isVisible
        else { return nil }
        switch trace.target {
        case .point(let point):
            return SpaceTracedPoint(point: point + 0)
        case .curve:
            guard case .space(.curve(let curve)) = function.statement, let mesh = meshes[function.id],
                  let piece = closestPiece(on: mesh, to: trace.pointer) else { return trace.last }
            return tracedPoint(on: curve, near: piece, pointer: trace.pointer)
        case .surface:
            guard let hit = hit(function, by: projection.ray(at: trace.pointer)) else { return trace.last }
            return tracedPoint(on: function, at: hit) ?? trace.last
        }
    }

    /// The part of a curve between two samples, and how far it is from the pointer.
    private struct CurvePiece {
        let distance: Double
        /// In units of the cube.
        let unit: SpacePoint
        let startInput: Double
        let endInput: Double
    }

    private func closestPiece(on mesh: SpaceMesh, to location: CGPoint) -> CurvePiece? {
        var closest: CurvePiece?, best = Double.infinity
        for line in mesh.lines {
            var last: (point: CGPoint, closeness: Double, sample: SpaceCurveSample, unit: SpacePoint)?
            for sample in line {
                let unit = projection.region.unit(mesh.region.point(sample.point))
                let (point, closeness) = projection.project(unit: unit)
                defer { last = (point, closeness, sample, unit) }
                guard let last, unit.isInCube(margin: 0.01) || last.unit.isInCube(margin: 0.01) else { continue }
                let distance = location.distance(toLineFrom: last.point, to: point)
                // Of two parts that cross on screen, the one in front is meant.
                guard distance - closeness < best else { continue }
                best = distance - closeness
                closest = CurvePiece(
                    distance: distance, unit: unit, startInput: last.sample.input, endInput: sample.input
                )
            }
        }
        return closest
    }

    /// The point at a round input.
    private func tracedPoint(
        on curve: SpaceCurve, near piece: CurvePiece, pointer: CGPoint
    ) -> SpaceTracedPoint {
        let point = curve.compiled()
        func distance(at input: Double) -> Double {
            let distance = projection.screenPoint(point(input)).distance(to: pointer)
            return distance.isFinite ? distance : .infinity
        }
        let lowest = lowestInput(of: distance, from: piece.startInput, to: piece.endInput, steps: 50)
        let start = [lowest, piece.startInput, piece.endInput].min { distance(at: $0) < distance(at: $1) }!
        let rounded = CurveTracer.rounded(start, scale: projection.mathScale) {
            simd.distance(point($0), point($1))
        }
        // Not past the end of the curve.
        let isOnCurve = curve.inputs.contains(rounded) && projection.region.contains(point(rounded))
        let input = isOnCurve ? rounded : start
        return SpaceTracedPoint(point: point(input) + 0, inputs: [(curve.inputName, input + 0)])
    }

    private func tracedPoint(on function: PlottedFunction, at hit: SpaceHit) -> SpaceTracedPoint? {
        let region = projection.region, unit = 1 / projection.mathScale
        let place = region.point(hit.point)
        switch function.spaceStatement {
        case .function(let function):
            let value = function.compiled(), axes = function.inputAxes
            let inputs = [axes.first, axes.second].map { axis in
                CurveTracer.rounded(place[axis], unit: unit).clamped(to: region.range(along: axis))
            }
            let rounded = function.point(inputs[0], inputs[1], value)
            if region.contains(rounded) { return SpaceTracedPoint(point: rounded + 0) }
            // Rounding can lead over the edge of a steep surface.
            let exact = function.point(place[axes.first], place[axes.second], value)
            return exact.isFinite ? SpaceTracedPoint(point: exact + 0) : nil
        case .cylindrical(let function):
            guard hit.inputs.count == 2 else { return nil }
            let radius = function.compiled()
            let angle = CurveTracer.rounded(hit.inputs[0], unit: unit / max(place.radius, unit))
                .clamped(to: function.angles)
            let height = CurveTracer.rounded(place.z, unit: unit)
            let point = CylindricalFunction.point(angle: angle, height: height, radius)
            guard point.isFinite else { return nil }
            return SpaceTracedPoint(
                point: point + 0,
                inputs: [("r", radius(SpacePoint(angle, height, 0)) + 0), ("θ", angle + 0)]
            )
        case .spherical(let function):
            guard hit.inputs.count == 2 else { return nil }
            let distance = function.compiled()
            let angle = CurveTracer.rounded(hit.inputs[0], unit: unit / max(place.radius, unit))
                .clamped(to: function.angles)
            let elevation = CurveTracer.rounded(hit.inputs[1], unit: unit / max(length(place), unit))
                .clamped(to: function.elevations)
            let point = SphericalFunction.point(angle: angle, elevation: elevation, distance)
            guard point.isFinite else { return nil }
            return SpaceTracedPoint(point: point + 0, inputs: [
                ("ρ", distance(SpacePoint(angle, elevation, 0)) + 0), ("θ", angle + 0), ("φ", elevation + 0),
            ])
        case .surface(let surface):
            guard hit.inputs.count == 2 else { return nil }
            return tracedPoint(on: surface, near: hit.inputs)
        case .equation(let equation):
            return SpaceTracedPoint(point: exactPoint(on: equation, near: place))
        case .curve, .points, .inequality, nil:
            return nil
        }
    }

    private func tracedPoint(on surface: SpaceSurface, near inputs: [Double]) -> SpaceTracedPoint? {
        let point = surface.compiled()
        let ranges = [surface.firstInputs, surface.secondInputs]
        let start = zip(inputs, ranges).map { $0.clamped(to: $1) }
        let rounded = (0..<2).map { index in
            func place(_ input: Double) -> SpacePoint {
                index == 0 ? point(input, start[1]) : point(start[0], input)
            }
            return CurveTracer.rounded(start[index], scale: projection.mathScale) {
                distance(place($0), place($1))
            }.clamped(to: ranges[index])
        }
        guard let result = [rounded, start].first(where: { point($0[0], $0[1]).isFinite }) else { return nil }
        return SpaceTracedPoint(
            point: point(result[0], result[1]) + 0,
            inputs: zip(surface.inputNames, result).map { ($0, $1 + 0) }
        )
    }

    /// Rounds the two coordinates that change the most along the surface, and calculates the third one.
    private func exactPoint(on equation: SpaceEquation, near place: SpacePoint) -> SpacePoint {
        let value = equation.compiled(), unit = 1 / projection.mathScale
        let slope = abs(slope(of: value, at: place, step: unit))
        let axis = SpaceAxis.allCases.max { slope[$0] < slope[$1] || !slope[$0].isFinite }!
        let rounded = SpacePoint { CurveTracer.rounded(place[$0], unit: unit) }
        // Rounding moves the point by a few screen points at most.
        let zero = closestZero(
            of: { value(rounded.replacing(axis, with: $0)) }, to: place[axis], step: 0.25 * unit
        )
        return (zero.map { rounded.replacing(axis, with: $0) } ?? place) + 0
    }
}

private extension PlottedFunction {
    /// Not solids, as the areas of the 2D graph can't be traced either.
    var isTraceableSurface: Bool {
        if case .space(.inequality) = statement { false } else { isSurface }
    }
}
