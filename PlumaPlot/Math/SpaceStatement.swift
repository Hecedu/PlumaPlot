//
//  SpaceStatement.swift
//  PlumaPlot
//

import Foundation
import simd

/// What a line of the 3D graph's sidebar says, unless it is a slider.
nonisolated enum SpaceStatement: Sendable, Equatable {
    /// One coordinate for each pair of the others, such as `z = x^2 + y^2`.
    case function(SpaceFunction)
    /// The distance from the z axis for each angle and height, such as `r = 2 + cos(3θ)`.
    case cylindrical(CylindricalFunction)
    /// The distance from the origin in each direction, such as `ρ = 2 + cos(3φ)`.
    case spherical(SphericalFunction)
    case curve(SpaceCurve)
    case surface(SpaceSurface)
    case points(SpacePointList)
    /// Any other equation in x, y, z, r, θ, ρ and φ.
    case equation(SpaceEquation)
    case inequality(SpaceInequality)
}

/// Which graph something is for.
nonisolated enum GraphDimensions: Sendable {
    case two, three

    var vocabulary: MathVocabulary { self == .two ? .real : .space }
}

nonisolated extension SpaceStatement {
    /// The function of a left side such as `z` or `f(x, y)`. Nothing if it is an equation, as in
    /// `z = x + z` or `r = x`.
    init?(body: [Token], signature: FunctionSignature) throws(MathExpression.ParseError) {
        let coordinate = signature.name.lowercased()
        let hasParameters = !signature.parameters.isEmpty
        let variables = Set(
            (hasParameters ? signature.parameters : distinctVariables(in: body)).map { $0.lowercased() }
        )
        if coordinate == "r", variables.isSubset(of: ["θ", "z"]) {
            self = .cylindrical(try CylindricalFunction(body: body, signature: signature))
            return
        }
        if coordinate == "ρ", variables.isSubset(of: ["θ", "φ"]) {
            self = .spherical(try SphericalFunction(body: body, signature: signature))
            return
        }
        if coordinate == "ρ", hasParameters {
            throw .init(message: "Write ρ with θ and φ, like ρ = 2 + cos(φ)")
        }
        if !hasParameters {
            // Such as `θ = 1`.
            if ["r", "θ", "ρ", "φ"].contains(coordinate) { return nil }
            let inputs = SpaceAxis(name: coordinate)?.inputNames ?? variables
            guard variables.isSubset(of: inputs)
                    || !variables.isSubset(of: MathVocabulary.space.coordinates) else { return nil }
        }
        self = .function(try SpaceFunction(body: body, signature: signature))
    }

    /// A curve or a surface.
    init(_ formula: TupleFormula, inputs: [String]) throws(MathExpression.ParseError) {
        guard inputs.count > 1 else {
            self = .curve(SpaceCurve(formula, input: inputs[0]))
            return
        }
        // Others are more likely to be missing a slider, as in `(a cos(t), a sin(t), t)`.
        let known: Set = ["s", "t", "u", "v", "x", "y", "z", "r", "θ", "ρ", "φ"]
        let hasParameters = formula.parameter != nil
        guard inputs.count == 2, hasParameters || known.isSuperset(of: inputs) else {
            throw .init(message: "Use t for a curve, or u and v for a surface")
        }
        self = .surface(SpaceSurface(formula, inputs: hasParameters ? inputs : inputs.sorted()))
    }
}

// MARK: - Functions

/// A coordinate that depends on the other two, such as `z = x^2 + y^2`.
nonisolated struct SpaceFunction: Sendable, Equatable {
    /// The function as written, with its left side filled in.
    let formula: MathFormula
    /// The coordinate that is calculated.
    let output: SpaceAxis
    private let inputs: [String: SpaceInput]

    init(body: [Token], signature: FunctionSignature?) throws(MathExpression.ParseError) {
        let syntax = try Parser.function(body)
        formula = signature?.formula(of: syntax) ?? MathFormula(name: "f", parameter: "x, y", body: syntax)

        guard let signature, !signature.parameters.isEmpty else {
            output = signature.flatMap { SpaceAxis(name: $0.name) } ?? .z
            inputs = SpaceInput.coordinates
            let variables = distinctVariables(in: body)
            guard output.inputNames.isSuperset(of: variables.map { $0.lowercased() }) else {
                let unknown = variables.filter {
                    !MathVocabulary.space.coordinates.contains($0.lowercased())
                }
                throw unknown.isEmpty ? .needsEquation : .uses(unknown, insteadOf: "x and y")
            }
            return
        }

        try signature.checkVariables(of: body)
        // Coordinates stand for themselves, and other letters for those that are left.
        var inputs: [String: SpaceInput] = [:]
        let named = Set(signature.parameters.compactMap(SpaceAxis.init(name:)))
        let hasCylindrical = signature.parameters.contains { ["r", "θ"].contains($0.lowercased()) }
        output = SpaceAxis(name: signature.name)
            ?? (named.contains(.z)
                ? SpaceAxis.allCases.first { !named.contains($0) && (named.count == 2 || $0 == .x) } : nil)
            ?? .z
        var free = [output.others.first, output.others.second].filter { !named.contains($0) }
        for name in signature.parameters {
            if let input = SpaceInput.coordinates[name.lowercased()] {
                // Those of spherical coordinates depend on all three.
                guard input != .component(output), output == .z || !hasCylindrical,
                      input != .distance, input != .elevation else {
                    throw .needsEquation
                }
                inputs[name] = input
            } else {
                inputs[name] = .component(free.removeFirst())
            }
        }
        self.inputs = inputs
    }

    /// A best-fit plane. Its formula has rounded numbers, which its values don't.
    init(_ plane: PlaneFit) throws(MathExpression.ParseError) {
        let statement = try MathStatement(parsing: plane.text, for: .three)
        guard case .space(.function(let function)) = statement else {
            throw .init(message: "This isn’t a function")
        }
        self = function
        exactPlane = plane
    }

    private var exactPlane: PlaneFit?

    /// The two coordinates it depends on.
    var inputAxes: (first: SpaceAxis, second: SpaceAxis) { output.others }

    /// The place on the surface for the two inputs. NaN or infinite where it is undefined.
    func point(_ first: Double, _ second: Double, _ value: SpaceFunctionClosure) -> SpacePoint {
        var point = SpacePoint.zero
        point[inputAxes.first] = first
        point[inputAxes.second] = second
        point[output] = value(point)
        return point
    }

    /// Ignores the coordinate that is calculated.
    func compiled() -> SpaceFunctionClosure {
        if let exactPlane { return { exactPlane.value(x: $0.x, y: $0.y) } }
        return formula.body.compiled(for: inputs)
    }
}

/// The distance from the z axis at each angle and height, such as `r = 2 + cos(3θ)`.
nonisolated struct CylindricalFunction: Sendable, Equatable {
    let formula: MathFormula
    /// The angles that draw the whole surface once. See `PolarFunction`.
    let angles: ClosedRange<Double>

    fileprivate init(body: [Token], signature: FunctionSignature) throws(MathExpression.ParseError) {
        let syntax = try Parser.function(body)
        try signature.checkVariables(of: body)
        formula = signature.formula(of: syntax)
        let radius = syntax.compiled(for: Self.inputs)
        // At heights that are unlikely to be special.
        let heights = [0.3819, -1.2361, 2.7183]
        let halfTurnCount = !syntax.variables.contains { $0.lowercased() == "θ" } ? 2
            : PolarFunction.halfTurnCount(of: heights.map { height in
                { radius(SpacePoint($0, height, 0)) }
            })
        angles = syntax.range(of: "θ", otherwise: 0...Double(halfTurnCount) * .pi)
    }

    /// The angle is the first number of a place, and the height the second one.
    private static let inputs: [String: SpaceInput] = ["θ": .component(.x), "z": .component(.y)]

    /// The distance from the axis for an angle and a height. Negative ones are on the opposite side.
    func compiled() -> SpaceFunctionClosure { formula.body.compiled(for: Self.inputs) }

    static func point(angle: Double, height: Double, _ radius: SpaceFunctionClosure) -> SpacePoint {
        let radius = radius(SpacePoint(angle, height, 0))
        return SpacePoint(radius * cos(angle), radius * sin(angle), height)
    }
}

/// The distance from the origin in each direction, such as `ρ = 2 + cos(3φ)`.
nonisolated struct SphericalFunction: Sendable, Equatable {
    let formula: MathFormula
    /// Around the z axis, as far as it takes to draw the whole surface once.
    let angles: ClosedRange<Double>
    /// Up from the plane of x and y. From straight down to straight up, unless a condition changes that.
    let elevations: ClosedRange<Double>

    fileprivate init(body: [Token], signature: FunctionSignature) throws(MathExpression.ParseError) {
        let syntax = try Parser.function(body)
        try signature.checkVariables(of: body)
        formula = signature.formula(of: syntax)
        let elevations = syntax.range(of: "φ", otherwise: -.pi / 2 ... .pi / 2)
        self.elevations = elevations
        let distance = syntax.compiled(for: Self.inputs)
        // Only whole turns lead to the same place. At heights that are unlikely to be special.
        let largest = Int((PolarFunction.largestAngle / (2 * .pi)).rounded())
        let turnCount = (1..<largest).first { count in
            [0.2361, 0.5279, 0.8541].map(elevations.value(at:)).allSatisfy { elevation in
                repeats(
                    { distance(SpacePoint($0, elevation, 0)) }, after: 2 * .pi * Double(count),
                    in: 0...PolarFunction.largestAngle
                )
            }
        } ?? largest
        angles = syntax.range(of: "θ", otherwise: 0...2 * .pi * Double(turnCount))
    }

    /// The angle around the axis is the first number of a place, and the one up from the plane the second.
    private static let inputs: [String: SpaceInput] = ["θ": .component(.x), "φ": .component(.y)]

    /// The distance from the origin for both angles. Negative ones are on the opposite side.
    func compiled() -> SpaceFunctionClosure { formula.body.compiled(for: Self.inputs) }

    static func point(angle: Double, elevation: Double, _ distance: SpaceFunctionClosure) -> SpacePoint {
        distance(SpacePoint(angle, elevation, 0)) * SpacePoint(
            cos(elevation) * cos(angle), cos(elevation) * sin(angle), sin(elevation)
        )
    }
}

private nonisolated extension MathSyntax {
    /// From the conditions, as far as they limit an angle.
    func range(of angle: String, otherwise range: ClosedRange<Double>) -> ClosedRange<Double> {
        let bounds = bounds(of: angle), limit = PolarFunction.largestAngle
        let lower = max(bounds.lower ?? range.lowerBound, -limit)
        let upper = min(bounds.upper ?? range.upperBound, limit)
        return lower < upper ? lower...upper : range
    }

    /// How far a variable goes, if all parts have conditions.
    func bounds(of variable: String) -> VariableBounds {
        guard case .pieces(let pieces) = self else { return VariableBounds() }
        let bounds = pieces.map { $0.condition?.bounds(of: variable) ?? VariableBounds() }
        let lower = bounds.compactMap(\.lower), upper = bounds.compactMap(\.upper)
        return VariableBounds(
            lower: lower.count == pieces.count ? lower.min() : nil,
            upper: upper.count == pieces.count ? upper.max() : nil
        )
    }
}

// MARK: - Curves, surfaces and points

/// Three coordinates that depend on one or two variables.
private nonisolated struct SpaceMap: Sendable, Equatable {
    let coordinates: [MathSyntax]
    var condition: MathCondition?
    var inputs: [String: SpaceInput] = [:]

    /// Not finite where it is undefined.
    func compiled() -> @Sendable (SpacePoint) -> SpacePoint {
        let x = coordinates[0].compiled(for: inputs), y = coordinates[1].compiled(for: inputs)
        let z = coordinates[2].compiled(for: inputs)
        guard let isTrue = condition?.compiled(for: inputs) else {
            return { SpacePoint(x($0), y($0), z($0)) }
        }
        return { isTrue($0) ? SpacePoint(x($0), y($0), z($0)) : SpacePoint(repeating: .nan) }
    }

    /// From the condition, or else until it repeats, or up to a limit.
    func range(of name: String, others: [Double], limit: Double) -> ClosedRange<Double> {
        let bounds = condition?.bounds(of: name) ?? VariableBounds()
        if let lower = bounds.lower, let upper = bounds.upper, lower <= upper { return lower...upper }
        if let lower = bounds.lower { return lower...max(limit, lower + limit) }
        if let upper = bounds.upper { return min(-limit, upper - limit)...upper }
        guard case .component(let axis) = inputs[name] else { return -limit...limit }
        let functions = coordinates.flatMap { coordinate in
            others.map { other -> (Double) -> Double in
                let value = coordinate.compiled(for: inputs)
                return { value(SpacePoint(repeating: other).replacing(axis, with: $0)) }
            }
        }
        return ParametricFunction.period(of: functions).map { 0...$0 } ?? -limit...limit
    }
}

/// A curve in space, such as `(cos(t), sin(t), t)`.
nonisolated struct SpaceCurve: Sendable, Equatable {
    let formula: TupleFormula
    let inputName: String
    /// Goes around once if the curve repeats, and otherwise from −100 to 100.
    let inputs: ClosedRange<Double>
    /// Where a condition ends the curve, and whether that point is a part of it.
    let ends: [SpaceCurveEnd]
    private let map: SpaceMap

    fileprivate init(_ formula: TupleFormula, input: String) {
        self.formula = formula
        inputName = input
        map = SpaceMap(
            coordinates: formula.tuples[0], condition: formula.condition, inputs: [input: .component(.x)]
        )
        inputs = map.range(of: input, others: [0], limit: ParametricFunction.limit)

        guard let condition = formula.condition else {
            ends = []
            return
        }
        let bounds = condition.bounds(of: input), isTrue = condition.compiled(for: map.inputs)
        let point = SpaceMap(coordinates: map.coordinates, inputs: map.inputs).compiled()
        let ends = [bounds.lower, bounds.upper].compactMap(\.self).map { end in
            SpaceCurveEnd(
                point: point(SpacePoint(end, 0, 0)), isIncluded: isTrue(SpacePoint(end, 0, 0))
            )
        }.filter { $0.point.isFinite }
        // A curve that closes has no ends.
        let isClosed = ends.count == 2 && ends.contains(where: \.isIncluded)
            && distance(ends[0].point, ends[1].point) <= 1e-9 * max(1, length(ends[0].point))
        self.ends = isClosed ? [] : ends
    }

    func compiled() -> @Sendable (Double) -> SpacePoint {
        let map = map.compiled()
        return { map(SpacePoint($0, 0, 0)) }
    }
}

nonisolated struct SpaceCurveEnd: Sendable, Equatable {
    let point: SpacePoint
    let isIncluded: Bool
}

/// A surface with two variables, such as `(u cos(v), u sin(v), v)`.
nonisolated struct SpaceSurface: Sendable, Equatable {
    let formula: TupleFormula
    let inputNames: [String]
    /// Go around once if the surface repeats, and otherwise from −10 to 10.
    let firstInputs: ClosedRange<Double>
    let secondInputs: ClosedRange<Double>
    private let map: SpaceMap

    private static let limit = 10.0

    fileprivate init(_ formula: TupleFormula, inputs: [String]) {
        self.formula = formula
        inputNames = inputs
        map = SpaceMap(
            coordinates: formula.tuples[0], condition: formula.condition,
            inputs: [inputs[0]: .component(.x), inputs[1]: .component(.y)]
        )
        // Values that are unlikely to be special.
        let others = [0.3819, 1.2361, -2.7183]
        firstInputs = map.range(of: inputs[0], others: others, limit: Self.limit)
        secondInputs = map.range(of: inputs[1], others: others, limit: Self.limit)
    }

    func compiled() -> @Sendable (Double, Double) -> SpacePoint {
        let map = map.compiled()
        return { map(SpacePoint($0, $1, 0)) }
    }
}

/// One or more points, such as `(1, 2, 3)`.
nonisolated struct SpacePointList: Sendable, Equatable {
    let formula: TupleFormula
    let points: [SpacePoint]

    init(_ formula: TupleFormula) throws(MathExpression.ParseError) {
        self.formula = formula
        points = formula.tuples.map { SpaceMap(coordinates: $0).compiled()(.zero) }
        guard points.allSatisfy(\.isFinite) else { throw .init(message: "A coordinate is undefined") }
    }
}

// MARK: - Equations

/// An equation in some of x, y, z, r, θ, ρ and φ, such as `x^2 + y^2 + z^2 = 9`.
nonisolated struct SpaceEquation: Sendable, Equatable {
    let left: MathSyntax
    let right: MathSyntax
    /// The sides to compare, which are equal in the same places.
    private let comparedLeft: MathSyntax
    private let comparedRight: MathSyntax

    init(left: [Token], right: [Token]) throws(MathExpression.ParseError) {
        self.init(between: try Parser.expression(left), and: try Parser.expression(right), isEquation: true)
        try checkVariables(in: left + right, of: "An equation")
    }

    /// - Parameter isEquation: Not for the boundary of an inequality, where the sides change places.
    fileprivate init(between left: MathSyntax, and right: MathSyntax, isEquation: Bool = false) {
        self.left = left
        self.right = right
        // A square is never negative, which would make its zeros hard to find.
        comparedLeft = isEquation && right.isZero ? left.withSameZeros : left
        comparedRight = isEquation && left.isZero ? right.withSameZeros : right
    }

    /// The size of the numbers that are compared, which limits the precision.
    func compiledMagnitude() -> SpaceFunctionClosure {
        let left = comparedLeft.compiled(for: SpaceInput.coordinates)
        let right = comparedRight.compiled(for: SpaceInput.coordinates)
        return { max(abs(left($0)), abs(right($0))) }
    }

    /// Zero where the equation is true.
    func compiled() -> SpaceFunctionClosure {
        let left = comparedLeft.compiled(for: SpaceInput.coordinates)
        let right = comparedRight.compiled(for: SpaceInput.coordinates)
        return { left($0) - right($0) }
    }
}

/// An inequality in some of x, y, z, r, θ, ρ and φ, such as `z > x^2 + y^2`.
nonisolated struct SpaceInequality: Sendable, Equatable {
    let left: MathSyntax
    let sign: MathSign
    let right: MathSyntax

    /// The difference of this is negative where a strict inequality is true, and zero or positive
    /// where another one is.
    let boundary: SpaceEquation

    init(left: [Token], sign: MathSign, right: [Token]) throws(MathExpression.ParseError) {
        self.left = try Parser.expression(left)
        self.sign = sign
        self.right = try Parser.expression(right)
        try checkVariables(in: left + right, of: "An inequality")
        boundary = sign == .less || sign == .greaterOrEqual
            ? SpaceEquation(between: self.left, and: self.right)
            : SpaceEquation(between: self.right, and: self.left)
    }

    /// Whether it is true at a place.
    func compiled() -> @Sendable (SpacePoint) -> Bool {
        let difference = boundary.compiled(), isStrict = sign.isStrict
        return { isStrict ? difference($0) < 0 : difference($0) >= 0 }
    }
}

private nonisolated func checkVariables(
    in tokens: [Token], of kind: String
) throws(MathExpression.ParseError) {
    let variables = distinctVariables(in: tokens)
    guard !variables.isEmpty else { throw .init(message: "\(kind) needs a variable, like x") }
    let unknown = variables.filter { !MathVocabulary.space.coordinates.contains($0.lowercased()) }
    guard unknown.isEmpty else { throw .uses(unknown, insteadOf: "only x, y and z") }
}

private nonisolated extension MathExpression.ParseError {
    static let needsEquation = Self(message: "Write an equation, like z = x + y")
}
