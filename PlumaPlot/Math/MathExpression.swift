//
//  MathExpression.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// What a line of the sidebar says: a function to graph, or an equation or inequality to solve.
nonisolated enum MathStatement: Sendable {
    case function(MathExpression)
    case polar(PolarFunction)
    case parametric(ParametricFunction)
    case points(PointList)
    case slider(SliderDefinition)
    case equation(MathEquation)
    /// An equation in both x and y.
    case relation(MathRelation)
    case inequality(MathInequality)
    /// Anything on the 3D graph but a slider.
    case space(SpaceStatement)

    /// `y = x^2` and `f(t) = t^2` define a function, and so does `x^2`. Anything else with an
    /// equals sign is an equation, such as `x^2 = 9`, `x = cos(x)` or
    /// `x^2 + y^2 = 9`. A function called r is a polar curve, unless it uses something else than θ.
    /// Functions can have conditions, as in `x^2 for x < 3`, which have signs of their own.
    /// Two coordinates are a point, as in `(2, 3)`, or a curve if they have a variable.
    ///
    /// The 3D graph has the same rules with one more coordinate.
    ///
    /// - Parameter sliderValues: The values of letters that have a slider, which is `a = 2`.
    init(
        parsing text: String, sliderValues: [String: Double] = [:], for dimensions: GraphDimensions = .two
    ) throws(MathExpression.ParseError) {
        let text = dimensions.vocabulary.withTypedLetters(text)
        guard text.utf8.count <= MathExpression.maximumLength else { throw .tooLong }
        let vocabulary = dimensions.vocabulary
        let conditionStart = conditionStart(in: text)
        guard let signIndex = text[..<(conditionStart ?? text.endIndex)]
            .firstIndex(where: { "=<>≤≥".contains($0) })
        else {
            let body = try tokenize(text[...], sliderValues, vocabulary)
            if startsWithTuple(body) {
                self = try Self(tuples: body, signature: nil, for: dimensions)
            } else {
                self = dimensions == .two
                    ? .function(try MathExpression(body: body, signature: nil))
                    : .space(.function(try SpaceFunction(body: body, signature: nil)))
            }
            return
        }
        let left = text[..<signIndex]
        if text[signIndex] != "=" {
            guard conditionStart == nil else { throw .onlyFunctionsHaveConditions }
            let (sign, right) = try MathSign.split(text[signIndex...])
            let leftTokens = try tokenize(left, sliderValues, vocabulary)
            let rightTokens = try tokenize(right, sliderValues, vocabulary)
            self = dimensions == .two
                ? .inequality(try MathInequality(left: leftTokens, sign: sign, right: rightTokens))
                : .space(.inequality(try SpaceInequality(left: leftTokens, sign: sign, right: rightTokens)))
            return
        }

        // `(x, y) = (cos(t), sin(t))` names the axes, not the curve.
        let axes = dimensions == .two ? "(x,y)" : "(x,y,z)"
        let namesAxes = left.filter { !$0.isWhitespace }.lowercased() == axes
        let signature = namesAxes ? nil : try FunctionSignature(reading: left, sliderValues, for: dimensions)
        // In `f(a) = a^2`, a is not the one with the slider.
        var sliderValues = sliderValues
        if let signature {
            for name in [signature.name] + signature.parameters { sliderValues[name] = nil }
        }
        let right = try tokenize(text[text.index(after: signIndex)...], sliderValues, vocabulary)
        if startsWithTuple(right) {
            self = try Self(tuples: right, signature: signature, for: dimensions)
            return
        }
        if let signature {
            if let slider = try SliderDefinition(body: right, signature: signature, vocabulary) {
                self = .slider(slider)
                return
            }
            if dimensions == .three {
                if let function = try SpaceStatement(body: right, signature: signature) {
                    self = .space(function)
                    return
                }
            } else if conditionStart != nil || !signature.isCircular(with: right) {
                self = signature.isPolar(with: right)
                    ? .polar(try PolarFunction(body: right, signature: signature))
                    : .function(try MathExpression(body: right, signature: signature))
                return
            }
        }
        guard conditionStart == nil else { throw .onlyFunctionsHaveConditions }
        let leftTokens = try tokenize(left, sliderValues, vocabulary)
        if dimensions == .three {
            self = .space(.equation(try SpaceEquation(left: leftTokens, right: right)))
        } else {
            self = isInXAndY(distinctVariables(in: leftTokens + right))
                ? .relation(try MathRelation(left: leftTokens, right: right))
                : .equation(try MathEquation(left: leftTokens, right: right))
        }
    }

    /// Points, or a curve or surface if they have variables.
    private init(
        tuples body: [Token], signature: FunctionSignature?, for dimensions: GraphDimensions
    ) throws(MathExpression.ParseError) {
        let (tuples, condition) = try Parser.tuples(body, for: dimensions)
        let inputs = try inputNames(of: body, signature: signature, for: dimensions)
        let formula = TupleFormula(
            name: signature?.name, parameter: signature?.parameterText, tuples: tuples, condition: condition
        )
        guard let input = inputs.first else {
            guard condition == nil else { throw .onlyFunctionsHaveConditions }
            self = dimensions == .two
                ? .points(try PointList(formula)) : .space(.points(try SpacePointList(formula)))
            return
        }
        guard tuples.count == 1 else { throw .init(message: "Write each curve on its own line") }
        self = dimensions == .two
            ? .parametric(ParametricFunction(formula, input: input))
            : .space(try SpaceStatement(formula, inputs: inputs))
    }

    /// The letters that need a slider before something can be read, such as a and b in `ax + b`.
    /// Nothing if that isn't all that is wrong with it.
    static func missingSliders(
        in text: String, sliderValues: [String: Double], for dimensions: GraphDimensions
    ) -> [String] {
        let text = dimensions.vocabulary.withTypedLetters(text)
        guard text.utf8.count <= MathExpression.maximumLength else { return [] }
        let vocabulary = dimensions.vocabulary
        var body = text[...], parameters: Set<String> = []
        if let equals = text.firstIndex(of: "="), let signature = try? FunctionSignature(
            reading: text[..<equals], sliderValues, for: dimensions
        ) {
            body = text[text.index(after: equals)...]
            parameters = Set(signature.parameters)
        }
        let words = body.matches(of: /\p{L}+/).map(\.output)
            .filter { !vocabulary.keywords.contains($0.lowercased()) }
            .map { distinctVariables(in: vocabulary.tokens(in: $0, sliderValues)) }
        let compact = body.filter { !$0.isWhitespace }

        // Those it depends on, and those that make `a(x)` a function rather than a product.
        var inputs = parameters, arguments = parameters
        let isInSpace = dimensions == .three
        if parameters.isEmpty {
            let isTuple = compact.hasPrefix("(") && compact.contains(",")
            let choices: [Set<String>] = !isInSpace ? [["x", "y"], ["θ"], ["t"]]
                : isTuple ? [["u", "v"], ["t"]] : [vocabulary.coordinates]
            let letters = Set(words.joined())
            for choice in choices where inputs.isEmpty {
                // The capitals of u, v and t are other letters in space.
                inputs = letters.filter { choice.contains(isInSpace && isTuple ? $0 : $0.lowercased()) }
                // On the 2D graph, `a(X)` is a product.
                arguments = isInSpace || inputs.isEmpty ? inputs : choice
            }
            // Points don't need another variable, as in `(a, b)`.
            guard isTuple || !inputs.isEmpty else { return [] }
        }

        var missing: [String] = []
        for word in words {
            let others = word.filter { !inputs.contains($0) }
            // More than one in a word is more likely a misspelled name, such as `sn(x)`.
            guard others.count <= 1 else { return [] }
            guard let name = others.first, !missing.contains(name) else { continue }
            guard vocabulary.canNameSlider(name), !arguments.contains(where: { argument in
                compact.contains("\(name)(\(argument))")
                    || isInSpace && compact.contains("\(name)(\(argument),")
            }) else { return [] }
            missing.append(name)
        }
        let trial = sliderValues.merging(missing.map { ($0, 1) }) { value, _ in value }
        let statement = try? MathStatement(parsing: text, sliderValues: trial, for: dimensions)
        return statement == nil ? [] : missing
    }

    /// Whether it is typeset in more than one line.
    var hasSeveralPieces: Bool {
        let body: MathSyntax? = switch self {
        case .function(let expression): expression.formula.body
        case .polar(let polar): polar.formula.body
        case .space(.function(let function)): function.formula.body
        case .space(.cylindrical(let function)): function.formula.body
        case .space(.spherical(let function)): function.formula.body
        default: nil
        }
        guard case .pieces(let pieces) = body else { return false }
        return pieces.count > 1
    }

    /// The curve, if this is one that follows a parameter.
    var curve: (any ParametricCurve)? {
        switch self {
        case .polar(let polar): polar
        case .parametric(let parametric): parametric
        default: nil
        }
    }
}

/// A function of one variable parsed from text such as `2x^2 - 3sin(x)`, `z = t` or `f(t) = t^2`.
///
/// Without a left side, `x^2` means `f(x) = x^2`.
nonisolated struct MathExpression: Sendable {
    /// Takes x and y in an equation of both, and otherwise only uses the first number.
    fileprivate typealias Function = @Sendable (Double, Double) -> Double

    /// Bounds the parser's recursion depth, so pasted junk can't overflow the stack.
    static let maximumLength = 500

    enum Axis {
        case horizontal, vertical

        var other: Self { self == .horizontal ? .vertical : .horizontal }
        var name: String { self == .horizontal ? "x" : "y" }
    }

    /// The axis the function's input runs along.
    let inputAxis: Axis

    /// The function as written, with its left side filled in.
    let formula: MathFormula

    /// Where the parts of a piecewise function start and end.
    let ends: [PieceEnd]

    private var function: Function

    init(parsing text: String, sliderValues: [String: Double] = [:]) throws(ParseError) {
        guard case .function(let expression) = try MathStatement(
            parsing: text, sliderValues: sliderValues
        ) else {
            throw ParseError(message: "This isn’t a function")
        }
        self = expression
    }

    fileprivate init(body: [Token], signature: FunctionSignature?) throws(ParseError) {
        let input = try inputNames(of: body, signature: signature, for: .two).first
        let syntax = try Parser.function(body)
        function = compile(syntax)
        ends = pieceEnds(in: syntax)
        formula = signature?.formula(of: syntax)
            ?? MathFormula(name: "f", parameter: input ?? "x", body: syntax)

        // The input runs across, except in `x = ` anything and in `f(y)`.
        let isSideways = formula.name.lowercased() == "x" || formula.parameter?.lowercased() == "y"
        inputAxis = isSideways ? .vertical : .horizontal
    }

    /// The straight line through all points with the same x or y.
    init(lineAt position: Double, on axis: Axis) {
        inputAxis = axis.other
        formula = MathFormula(
            name: axis.name, parameter: nil, body: .number(position, text: String(position))
        )
        ends = []
        function = { _, _ in position }
    }

    /// A best-fit line. Its formula has rounded numbers, which its values don't.
    init(_ line: LineFit) throws(ParseError) {
        self = try MathExpression(parsing: line.text)
        function = { x, _ in line.slope * x + line.intercept }
    }

    /// The function's value; NaN or infinite where it is undefined.
    func value(at input: Double) -> Double {
        function(input, 0)
    }

    /// The value of text without a variable, such as `pi/2`.
    static func constant(
        parsing text: String, sliderValues: [String: Double] = [:]
    ) throws(ParseError) -> Double {
        // The parser's own messages are about functions.
        guard let expression = try? MathExpression(parsing: text, sliderValues: sliderValues),
              !text.contains("="), !expression.formula.body.hasVariable else {
            throw .notANumber
        }
        return expression.value(at: 0)
    }

    struct ParseError: Error, Equatable {
        let message: String

        static let tooLong = ParseError(message: "This function is too long")
        static let notANumber = ParseError(message: "Enter a number, like 2 or pi/2")
        static let onlyFunctionsHaveConditions = ParseError(message: "Only functions can have conditions")

        static func usesItself(_ name: String) -> ParseError {
            ParseError(message: "“\(name)” can’t be defined using itself")
        }

        static func uses(_ variables: [String], insteadOf allowed: String) -> ParseError {
            ParseError(message: "Use \(allowed), not \(variables.formatted(.list(type: .and)))")
        }
    }
}

/// An end of a part of a piecewise function, where it doesn't go on with the next part.
nonisolated struct PieceEnd: Equatable, Sendable {
    let input: Double
    let value: Double
    /// Whether the function has this value, rather than only getting there.
    let isIncluded: Bool
}

/// The distance from the origin at each angle, such as `r = 2cos(θ)`.
nonisolated struct PolarFunction: ParametricCurve {
    let formula: MathFormula

    /// The angles that draw the whole curve once. Curves that never repeat, like spirals, stop
    /// after `maximumTurnCount`. Starts at 0, unless a condition allows negative angles.
    let inputs: ClosedRange<Double>
    let inputName = "θ"

    /// Where the parts of a piecewise function start and end.
    let ends: [PieceEnd]

    private static let maximumTurnCount = 20
    static let largestAngle = Double(2 * maximumTurnCount) * .pi

    private let function: MathExpression.Function

    fileprivate init(body: [Token], signature: FunctionSignature) throws(MathExpression.ParseError) {
        let syntax = try Parser.function(body)
        formula = signature.formula(of: syntax)
        let function = compile(syntax)
        self.function = function
        let start = (boundaries(in: syntax).min() ?? 0).clamped(to: -Self.largestAngle...0)
        let angles = start...Double(Self.halfTurnCount(of: [{ function($0, 0) }])) * .pi
        inputs = angles
        ends = pieceEnds(in: syntax).filter { angles.contains($0.input) }
    }

    /// The distance from the origin; NaN or infinite where it is undefined. Negative ones are on
    /// the opposite side.
    func radius(at angle: Double) -> Double {
        function(angle, 0)
    }

    var endPoints: [CurveEnd] {
        ends.map { end in
            CurveEnd(
                point: CGPoint(x: end.value * cos(end.input), y: end.value * sin(end.input)),
                isIncluded: end.isIncluded
            )
        }.withoutClosedOnes
    }

    func point(at angle: Double) -> CGPoint {
        let radius = radius(at: angle)
        return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
    }

    /// How many half turns it takes until the curve repeats. After an odd number the angle points
    /// the other way, so the distance has to be the opposite.
    ///
    /// - Parameter radii: The distance at each angle, and others that have to repeat too.
    static func halfTurnCount(of radii: [(Double) -> Double]) -> Int {
        let maximum = 2 * maximumTurnCount
        return (1..<maximum).first { count in
            radii.allSatisfy { radius in
                repeats(
                    radius, after: Double(count) * .pi, in: 0...largestAngle,
                    isOpposite: !count.isMultiple(of: 2)
                )
            }
        } ?? maximum
    }

    static func == (first: PolarFunction, second: PolarFunction) -> Bool {
        first.formula == second.formula
    }
}

/// Whether a function has the same values again after a while, or else the opposite ones.
nonisolated func repeats(
    _ function: (Double) -> Double, after period: Double, in range: ClosedRange<Double>,
    isOpposite: Bool = false
) -> Bool {
    (0..<200).allSatisfy { index in
        // Irregular enough to stay clear of poles.
        let input = range.value(at: (Double(index) + 0.3819) / 200)
        let value = function(input), other = function(input + period)
        guard value.isFinite, other.isFinite else { return value.isFinite == other.isFinite }
        let expected = isOpposite ? -value : value
        return abs(other - expected) <= 1e-6 * max(abs(value), min(1, abs(other)))
    }
}

/// A curve with a function for each coordinate, such as `(cos(t), sin(t))`.
nonisolated struct ParametricFunction: ParametricCurve {
    let formula: TupleFormula
    let inputName: String

    /// Goes around once if the curve repeats, and otherwise from −100 to 100. A condition can make
    /// it shorter or longer.
    let inputs: ClosedRange<Double>
    let endPoints: [CurveEnd]

    static let limit = 100.0
    private static let maximumPeriod = 40

    private let xFunction: MathExpression.Function
    private let yFunction: MathExpression.Function

    fileprivate init(_ formula: TupleFormula, input: String) {
        self.formula = formula
        inputName = input
        let coordinates = formula.tuples[0], condition = formula.condition

        // Undefined where the condition isn't true.
        func limited(_ syntax: MathSyntax) -> MathSyntax {
            condition == nil ? syntax : .pieces([MathPiece(value: syntax, condition: condition)])
        }
        let x = compile(limited(coordinates[0])), y = compile(limited(coordinates[1]))
        xFunction = x
        yFunction = y
        inputs = condition.map(Self.inputs(for:))
            ?? Self.period(of: [{ x($0, 0) }, { y($0, 0) }]).map { 0...$0 }
            ?? -Self.limit...Self.limit

        let freeY = compile(coordinates[1])
        endPoints = pieceEnds(in: limited(coordinates[0])).compactMap { end in
            let y = freeY(end.input, 0)
            guard y.isFinite else { return nil }
            return CurveEnd(point: CGPoint(x: end.value, y: y), isIncluded: end.isIncluded)
        }.withoutClosedOnes
    }

    func point(at input: Double) -> CGPoint {
        CGPoint(x: xFunction(input, 0), y: yFunction(input, 0))
    }

    /// The shortest of the usual periods: whole numbers, and multiples of π.
    static func period(of coordinates: [(Double) -> Double]) -> Double? {
        let numbers = (1...maximumPeriod).map(Double.init)
        return (numbers + numbers.map { $0 * .pi }).sorted().first { period in
            coordinates.allSatisfy { repeats($0, after: period, in: -limit...limit) }
        }
    }

    /// From the first number in the condition to the last one, or further where it stays true.
    private static func inputs(for condition: MathCondition) -> ClosedRange<Double> {
        let piece = MathPiece(value: .number(0, text: "0"), condition: condition)
        let boundaries = boundaries(in: .pieces([piece]))
        guard let first = boundaries.first, let last = boundaries.last else {
            return -limit...limit
        }
        let isTrue = compile(condition)
        let isOpenBefore = isTrue(first - 1e-9 * max(1, abs(first)), 0)
        let isOpenAfter = isTrue(last + 1e-9 * max(1, abs(last)), 0)
        return (isOpenBefore ? min(first, -limit) : first)...(isOpenAfter ? max(last, limit) : last)
    }

    static func == (first: ParametricFunction, second: ParametricFunction) -> Bool {
        first.formula.tuples == second.formula.tuples && first.formula.condition == second.formula.condition
    }
}

/// One or more points, such as `(2, 3)`.
nonisolated struct PointList: Sendable {
    let formula: TupleFormula
    let points: [CGPoint]

    fileprivate init(_ formula: TupleFormula) throws(MathExpression.ParseError) {
        self.formula = formula
        points = formula.tuples.map { CGPoint(x: compile($0[0])(0, 0), y: compile($0[1])(0, 0)) }
        guard points.allSatisfy(\.isFinite) else { throw .init(message: "A coordinate is undefined") }
    }
}

/// A letter with a value to change, such as `a = 2` or `a = 2 for 0 <= a <= 5`.
nonisolated struct SliderDefinition: Sendable, Equatable {
    let name: String
    let value: Double
    /// The value as written.
    let syntax: MathSyntax
    let condition: MathCondition?
    /// From the condition, or else wide enough for the value.
    let range: ClosedRange<Double>

    /// Nothing for functions such as `a = 2x`, or `a = 2 for x < 3`.
    init?(
        body: [Token], signature: FunctionSignature, _ vocabulary: MathVocabulary
    ) throws(MathExpression.ParseError) {
        guard signature.parameters.isEmpty, vocabulary.canNameSlider(signature.name) else { return nil }
        let end = body.firstIndex { token in
            if case .keyword = token { true } else { token == .symbol("{") }
        } ?? body.endIndex
        guard end > 0, distinctVariables(in: body[..<end]).isEmpty,
              distinctVariables(in: body[end...]).allSatisfy({ $0 == signature.name })
        else { return nil }

        let (syntax, condition) = try Parser.slider(body)
        name = signature.name
        self.syntax = syntax
        self.condition = condition
        value = compile(syntax)(0, 0) + 0
        let isNumber = !body.contains { if case .slider = $0 { true } else { false } }
        guard isNumber, value.isFinite else {
            throw .init(message: "A slider needs a number, like \(name) = 2")
        }
        guard let condition else {
            range = Self.usualRange(for: value)
            return
        }
        let ends = boundaries(in: .pieces([MathPiece(value: syntax, condition: condition)]))
        guard let first = ends.first, let last = ends.last, first < last else {
            throw .init(message: "Write the range like 0 <= \(name) <= 5")
        }
        range = min(first, value)...max(last, value)
    }

    /// From −10 to 10, or as far as the next 1, 2 or 5 times a power of ten.
    private static func usualRange(for value: Double) -> ClosedRange<Double> {
        let size = abs(value)
        guard size > 10 else { return -10...10 }
        let limit = GridSpacing.roundNumber(atLeast: size)
        return -limit...limit
    }

    /// The text with another value, which is rounded to steps that are easy to hit.
    static func text(
        _ text: String, withValue value: Double, in range: ClosedRange<Double>
    ) -> String {
        guard let equals = text.firstIndex(of: "=") else { return text }
        let span = range.upperBound - range.lowerBound
        let exponent = floor(log10(span / 100) + 1e-9)
        let step = pow(10, exponent)
        // The steps inside of the range, which may end between two of them.
        let first = (range.lowerBound / step - 1e-9).rounded(.up)
        let last = (range.upperBound / step + 1e-9).rounded(.down)
        let rounded = min(max((value / step).rounded(), first), last) * step
        let number = String(rounded, maximumDecimals: max(0, -Int(exponent)))
        let condition = conditionStart(in: text).map { " " + text[$0...] } ?? ""
        return "\(text[...equals]) \(number)\(condition)"
    }
}

/// An equation in one variable, such as `x^2 = 9`.
nonisolated struct MathEquation: Sendable {
    let left: MathSyntax
    let right: MathSyntax
    let variable: String

    /// The axis solutions are on: the vertical one for y, and the horizontal one for all others.
    var variableAxis: MathExpression.Axis {
        variable.lowercased() == "y" ? .vertical : .horizontal
    }

    private let leftFunction: MathExpression.Function
    private let rightFunction: MathExpression.Function

    fileprivate init(left: [Token], right: [Token]) throws(MathExpression.ParseError) {
        self.left = try Parser.expression(left)
        self.right = try Parser.expression(right)
        let variables = distinctVariables(in: left + right)
        guard let variable = variables.first else {
            throw .init(message: "An equation needs a variable, like x")
        }
        guard Set(variables.map { $0.lowercased() }) != ["r", "θ"] else {
            throw .init(message: "Write polar curves like r = 2cos(θ)")
        }
        guard variables.count == 1 else { throw .uses(variables, insteadOf: "only x and y") }
        self.variable = variable
        leftFunction = compile(self.left)
        rightFunction = compile(self.right)
    }

    /// Zero where the equation is true.
    func difference(at value: Double) -> Double {
        leftFunction(value, 0) - rightFunction(value, 0)
    }

    /// The size of the larger side.
    func magnitude(at value: Double) -> Double {
        max(abs(leftFunction(value, 0)), abs(rightFunction(value, 0)))
    }
}

/// An equation in x and y, such as `x^2 + y^2 = 9`.
nonisolated struct MathRelation: Sendable, Equatable {
    let left: MathSyntax
    let right: MathSyntax

    /// The sides to compare, which are equal in the same places.
    private let comparedLeft: MathSyntax
    private let comparedRight: MathSyntax
    private let leftFunction: MathExpression.Function
    private let rightFunction: MathExpression.Function

    fileprivate init(left: [Token], right: [Token]) throws(MathExpression.ParseError) {
        self.init(between: try Parser.expression(left), and: try Parser.expression(right), isEquation: true)
    }

    /// - Parameter isEquation: Not for the boundary of an inequality, where the sides change places.
    fileprivate init(between left: MathSyntax, and right: MathSyntax, isEquation: Bool = false) {
        self.left = left
        self.right = right
        // A square is never negative, which would make its zeros hard to find.
        comparedLeft = isEquation && right.isZero ? left.withSameZeros : left
        comparedRight = isEquation && left.isZero ? right.withSameZeros : right
        leftFunction = compile(comparedLeft, hasY: true)
        rightFunction = compile(comparedRight, hasY: true)
    }

    /// Zero where the equation is true.
    func difference(at point: CGPoint) -> Double {
        leftFunction(point.x, point.y) - rightFunction(point.x, point.y)
    }

    /// Calculates the same as `difference(at:)`, but shares nothing with it. See `concurrentMap`.
    func compiledDifference() -> @Sendable (CGPoint) -> Double {
        let left = compile(comparedLeft, hasY: true), right = compile(comparedRight, hasY: true)
        return { left($0.x, $0.y) - right($0.x, $0.y) }
    }

    /// The size of the larger side.
    func magnitude(at point: CGPoint) -> Double {
        max(abs(leftFunction(point.x, point.y)), abs(rightFunction(point.x, point.y)))
    }

    static func == (first: MathRelation, second: MathRelation) -> Bool {
        first.left == second.left && first.right == second.right
    }
}

/// An inequality in x, y or both, such as `y > x^2`. Any other single variable runs across, like x.
nonisolated struct MathInequality: Sendable {
    let left: MathSyntax
    let sign: MathSign
    let right: MathSyntax

    /// The difference of this is negative where a strict inequality is true, and zero or positive
    /// where another one is.
    let boundary: MathRelation

    fileprivate init(left: [Token], sign: MathSign, right: [Token]) throws(MathExpression.ParseError) {
        self.left = try Parser.expression(left)
        self.sign = sign
        self.right = try Parser.expression(right)
        let variables = distinctVariables(in: left + right)
        guard !variables.isEmpty else {
            throw .init(message: "An inequality needs a variable, like x")
        }
        guard variables.count == 1 || isInXAndY(variables) else {
            throw .uses(variables, insteadOf: "only x and y")
        }
        boundary = sign == .less || sign == .greaterOrEqual
            ? MathRelation(between: self.left, and: self.right)
            : MathRelation(between: self.right, and: self.left)
    }
}

private nonisolated extension MathSign {
    /// The sign that the text of an inequality starts with, and what is on its right.
    static func split(
        _ text: Substring
    ) throws(MathExpression.ParseError) -> (sign: MathSign, right: Substring) {
        var rest = text
        let symbol = rest.removeFirst()
        let hasEquals = rest.first == "="
        if hasEquals { rest.removeFirst() }
        let sign: MathSign
        switch (symbol, hasEquals) {
        case ("<", false): sign = .less
        case (">", false): sign = .greater
        case ("<", true), ("≤", false): sign = .lessOrEqual
        case (">", true), ("≥", false): sign = .greaterOrEqual
        default: throw .init(message: "Unexpected “=”")
        }
        guard !rest.contains(where: { "=<>≤≥".contains($0) }) else {
            throw .init(message: "Use only one inequality sign")
        }
        return (sign, rest)
    }
}

nonisolated extension MathSyntax {
    var isZero: Bool {
        if case .number(0, _) = withoutParentheses { true } else { false }
    }

    /// Simpler math that is zero in the same places: `x - y` for `(x - y)^2`.
    var withSameZeros: MathSyntax {
        switch self {
        case .parentheses(let content), .negative(let content), .positive(let content),
             .call("sqrt", power: nil, argument: let content),
             .call("abs", power: nil, argument: let content):
            return content.withSameZeros
        case .power(let base, let exponent):
            guard case .number(let value, _) = exponent.withoutParentheses, value > 0 else {
                return self
            }
            return base.withSameZeros
        default:
            return self
        }
    }
}

/// The variables a function depends on: its parameters, or else all letters of its body. None for a
/// constant such as `z = 5`, and one at most on the 2D graph.
private nonisolated func inputNames(
    of body: [Token], signature: FunctionSignature?, for dimensions: GraphDimensions
) throws(MathExpression.ParseError) -> [String] {
    let variables = distinctVariables(in: body)
    if let signature {
        if variables.contains(signature.name) { throw .usesItself(signature.name) }
        try signature.checkVariables(of: body)
        if !signature.parameters.isEmpty { return signature.parameters }
    }
    guard dimensions == .three || variables.count <= 1 else {
        throw .uses(variables, insteadOf: "one variable")
    }
    return variables
}

// MARK: - Evaluation

/// Turns the expression into nested closures, which evaluate faster than walking the tree.
///
/// - Parameter hasY: Whether y is the second variable, rather than any variable being the first.
private nonisolated func compile(
    _ syntax: MathSyntax, hasY: Bool = false
) -> MathExpression.Function {
    switch syntax {
    case .number(let value, _):
        return { _, _ in value }
    case .constant(let name):
        let value = constantValues[name]!
        return { _, _ in value }
    case .variable(let name):
        if hasY && name.lowercased() == "y" { return { _, y in y } }
        return { x, _ in x }
    case .slider(_, let value):
        return { _, _ in value }
    case .parentheses(let content), .positive(let content):
        return compile(content, hasY: hasY)
    case .negative(let operand):
        let operand = compile(operand, hasY: hasY)
        return { -operand($0, $1) }
    case .sum(let left, let right):
        let left = compile(left, hasY: hasY), right = compile(right, hasY: hasY)
        return { left($0, $1) + right($0, $1) }
    case .difference(let left, let right):
        let left = compile(left, hasY: hasY), right = compile(right, hasY: hasY)
        return { left($0, $1) - right($0, $1) }
    case .product(let left, let right, _):
        let left = compile(left, hasY: hasY), right = compile(right, hasY: hasY)
        return { left($0, $1) * right($0, $1) }
    case .quotient(let left, let right):
        let left = compile(left, hasY: hasY), right = compile(right, hasY: hasY)
        return { left($0, $1) / right($0, $1) }
    case .power(let base, let exponent):
        let base = compile(base, hasY: hasY), exponent = compile(exponent, hasY: hasY)
        return { pow(base($0, $1), exponent($0, $1)) }
    case .call(let name, let exponent, let argument):
        let function = realFunctions[name]!, argument = compile(argument, hasY: hasY)
        guard let exponent = exponent.map({ compile($0, hasY: hasY) }) else {
            return { function(argument($0, $1)) }
        }
        return { pow(function(argument($0, $1)), exponent($0, $1)) }
    case .pieces(let pieces):
        let pieces = pieces.map { piece in
            (value: compile(piece.value, hasY: hasY), isTrue: compile(piece.condition, hasY: hasY))
        }
        return { x, y in pieces.first { $0.isTrue(x, y) }?.value(x, y) ?? .nan }
    }
}

private nonisolated func compile(
    _ condition: MathCondition?, hasY: Bool = false
) -> @Sendable (Double, Double) -> Bool {
    guard let condition else { return { _, _ in true } }
    let sides = condition.sides.map { compile($0, hasY: hasY) }, signs = condition.signs
    return { x, y in
        signs.indices.allSatisfy { signs[$0].isTrue(sides[$0](x, y), sides[$0 + 1](x, y)) }
    }
}

// MARK: - Ends of pieces

/// The numbers that conditions compare the variable itself with, in ascending order.
private nonisolated func boundaries(in syntax: MathSyntax) -> [Double] {
    guard case .pieces(let pieces) = syntax else { return [] }
    var numbers: Set<Double> = []
    for condition in pieces.compactMap(\.condition) {
        for (left, right) in zip(condition.sides, condition.sides.dropFirst()) {
            for (side, other) in [(left, right), (right, left)] {
                guard case .variable = side.withoutParentheses, !other.hasVariable else { continue }
                let number = compile(other)(0, 0)
                // Adding zero turns -0 into 0.
                if number.isFinite { numbers.insert(number + 0) }
            }
        }
    }
    return numbers.sorted()
}

/// Compares the parts on both sides of each boundary with the value there. Where they agree, the
/// function just goes on.
private nonisolated func pieceEnds(in syntax: MathSyntax) -> [PieceEnd] {
    guard case .pieces(let pieces) = syntax else { return [] }
    let values = pieces.map { compile($0.value) }
    let conditions = pieces.map { compile($0.condition) }

    func isSame(_ first: Double?, _ second: Double?) -> Bool {
        guard let first, let second else { return false }
        return abs(first - second) <= 1e-9 * max(1, abs(first), abs(second))
    }
    return boundaries(in: syntax).flatMap { boundary -> [PieceEnd] in
        /// What the part used at a place is worth at the boundary.
        func value(ofPartAt place: Double) -> Double? {
            guard let index = conditions.firstIndex(where: { $0(place, 0) }) else { return nil }
            let value = values[index](boundary, 0)
            return value.isFinite ? value : nil
        }
        let step = 1e-9 * max(1, abs(boundary))
        let exact = value(ofPartAt: boundary)
        var limits = [boundary - step, boundary + step].map(value(ofPartAt:))
        if limits.allSatisfy({ isSame($0, exact) }) { return [] }
        if isSame(limits[0], limits[1]) { limits.removeLast() }
        var ends = limits.compactMap { $0 }.filter { !isSame($0, exact) }
            .map { PieceEnd(input: boundary, value: $0, isIncluded: false) }
        if let exact { ends.append(PieceEnd(input: boundary, value: exact, isIncluded: true)) }
        return ends
    }
}
