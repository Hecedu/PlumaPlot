//
//  SpaceCompiler.swift
//  PlumaPlot
//

import Foundation
import simd

/// A place in space, or a direction.
typealias SpacePoint = SIMD3<Double>

nonisolated enum SpaceAxis: Int, CaseIterable, Sendable {
    case x, y, z

    var name: String { ["x", "y", "z"][rawValue] }

    init?(name: String) {
        guard let axis = Self.allCases.first(where: { $0.name == name.lowercased() }) else { return nil }
        self = axis
    }

    /// The coordinates it can be calculated from.
    var inputNames: Set<String> {
        self == .z ? ["x", "y", "r", "θ"] : [others.first.name, others.second.name]
    }

    /// The other two, in alphabetical order.
    var others: (first: SpaceAxis, second: SpaceAxis) {
        switch self {
        case .x: (.y, .z)
        case .y: (.x, .z)
        case .z: (.x, .y)
        }
    }

    var direction: SpacePoint { .zero.replacing(self, with: 1) }
}

nonisolated extension SpacePoint {
    init(_ values: (SpaceAxis) -> Double) { self.init(values(.x), values(.y), values(.z)) }

    subscript(axis: SpaceAxis) -> Double {
        get { self[axis.rawValue] }
        set { self[axis.rawValue] = newValue }
    }

    func replacing(_ axis: SpaceAxis, with value: Double) -> SpacePoint {
        var place = self
        place[axis] = value
        return place
    }

    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }

    /// How far it is from the z axis.
    var radius: Double { hypot(x, y) }

    /// Around the z axis, from 0 to 2π.
    var angle: Double {
        let angle = atan2(y, x)
        return angle < 0 ? angle + 2 * .pi : angle
    }

    /// Up from the plane of x and y, from −π/2 to π/2.
    var elevation: Double { atan2(z, radius) }

    /// With a length of one. Zero if it is too short, or infinite.
    func normalized(longerThan limit: Double = 0) -> SpacePoint {
        let length = length(self)
        return length > limit && length.isFinite ? self / length : .zero
    }
}

/// What a variable stands for, at a place.
nonisolated enum SpaceInput: Equatable, Sendable {
    /// One of the three numbers of a place.
    case component(SpaceAxis)
    /// Cylindrical coordinates.
    case radius, angle
    /// Spherical coordinates, together with the angle.
    case distance, elevation

    static let coordinates: [String: SpaceInput] = [
        "x": .component(.x), "y": .component(.y), "z": .component(.z), "r": .radius, "θ": .angle,
        "ρ": .distance, "φ": .elevation,
    ]
}

/// A number for each place. Closures shouldn't be shared between cores, see `concurrentMap`.
typealias SpaceFunctionClosure = @Sendable (SpacePoint) -> Double

/// How fast a function changes along each axis.
nonisolated func slope(of function: SpaceFunctionClosure, at place: SpacePoint, step: Double) -> SpacePoint {
    SpacePoint { axis in
        let change = step * axis.direction
        return (function(place + change) - function(place - change)) / (2 * step)
    }
}

nonisolated extension MathSyntax {
    /// Like `compile` for the 2D graph, but with several variables.
    ///
    /// - Parameter inputs: What the variables stand for. NaN for any others.
    func compiled(for inputs: [String: SpaceInput]) -> SpaceFunctionClosure {
        switch self {
        case .number(let value, _), .slider(_, let value):
            return { _ in value }
        case .constant(let name):
            let value = Self.value(ofConstant: name)
            return { _ in value }
        case .variable(let name):
            switch inputs[name] ?? inputs[name.lowercased()] {
            case .component(let axis):
                let index = axis.rawValue
                return { $0[index] }
            case .radius: return { $0.radius }
            case .angle: return { $0.angle }
            case .distance: return { length($0) }
            case .elevation: return { $0.elevation }
            case nil: return { _ in .nan }
            }
        case .parentheses(let content), .positive(let content):
            return content.compiled(for: inputs)
        case .negative(let operand):
            let operand = operand.compiled(for: inputs)
            return { -operand($0) }
        case .sum(let left, let right):
            let left = left.compiled(for: inputs), right = right.compiled(for: inputs)
            return { left($0) + right($0) }
        case .difference(let left, let right):
            let left = left.compiled(for: inputs), right = right.compiled(for: inputs)
            return { left($0) - right($0) }
        case .product(let left, let right, _):
            let left = left.compiled(for: inputs), right = right.compiled(for: inputs)
            return { left($0) * right($0) }
        case .quotient(let left, let right):
            let left = left.compiled(for: inputs), right = right.compiled(for: inputs)
            return { left($0) / right($0) }
        case .power(let base, let exponent):
            let base = base.compiled(for: inputs)
            // By far the most common one, and much faster this way.
            if case .number(2, _) = exponent.withoutParentheses {
                return {
                    let value = base($0)
                    return value * value
                }
            }
            let exponent = exponent.compiled(for: inputs)
            return { pow(base($0), exponent($0)) }
        case .call(let name, let exponent, let argument):
            let function = Self.function(named: name), argument = argument.compiled(for: inputs)
            guard let exponent = exponent.map({ $0.compiled(for: inputs) }) else {
                return { function(argument($0)) }
            }
            return { pow(function(argument($0)), exponent($0)) }
        case .pieces(let pieces):
            let pieces = pieces.map { piece in
                (
                    value: piece.value.compiled(for: inputs),
                    isTrue: piece.condition?.compiled(for: inputs) ?? { _ in true }
                )
            }
            return { point in pieces.first { $0.isTrue(point) }?.value(point) ?? .nan }
        }
    }
}

/// How far a variable goes. Missing where nothing stops it.
nonisolated struct VariableBounds: Equatable, Sendable {
    var lower: Double?
    var upper: Double?

    mutating func limit(above number: Double) { lower = max(lower ?? number, number) }
    mutating func limit(below number: Double) { upper = min(upper ?? number, number) }
}

nonisolated extension MathCondition {
    func compiled(for inputs: [String: SpaceInput]) -> @Sendable (SpacePoint) -> Bool {
        let parts = all.map { condition in
            (sides: condition.sides.map { $0.compiled(for: inputs) }, signs: condition.signs)
        }
        return { point in
            parts.allSatisfy { sides, signs in
                signs.indices.allSatisfy { signs[$0].isTrue(sides[$0](point), sides[$0 + 1](point)) }
            }
        }
    }

    /// The smallest and the largest number that it lets a variable be, as far as it compares the
    /// variable itself with numbers.
    func bounds(of variable: String) -> VariableBounds {
        var bounds = VariableBounds()
        for condition in all {
            for (index, sign) in condition.signs.enumerated() {
                let sides = [condition.sides[index], condition.sides[index + 1]].map(\.withoutParentheses)
                for (side, other, isFirst) in [(sides[0], sides[1], true), (sides[1], sides[0], false)] {
                    guard case .variable(variable) = side, !other.hasVariable else { continue }
                    let number = other.compiled(for: [:])(.zero) + 0
                    guard number.isFinite else { continue }
                    let isBelow = (sign == .less || sign == .lessOrEqual) == isFirst
                    if isBelow || sign == .equal { bounds.limit(below: number) }
                    if !isBelow || sign == .equal { bounds.limit(above: number) }
                }
            }
        }
        return bounds
    }
}
