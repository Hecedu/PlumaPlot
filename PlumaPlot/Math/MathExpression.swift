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

    /// `y = x^2` and `f(t) = t^2` define a function, and so does `x^2`. Anything else with an
    /// equals sign is an equation, such as `x^2 = 9`, `x = cos(x)` or
    /// `x^2 + y^2 = 9`. A function called r is a polar curve, unless it uses something else than θ.
    /// Functions can have conditions, as in `x^2 for x < 3`, which have signs of their own.
    /// Two coordinates are a point, as in `(2, 3)`, or a curve if they have a variable.
    ///
    /// - Parameter parameters: The values of letters that have a slider, which is `a = 2`.
    init(
        parsing text: String, parameters: [String: Double] = [:]
    ) throws(MathExpression.ParseError) {
        let text = text.replacing(/theta/.ignoresCase(), with: "θ")
        guard text.utf8.count <= MathExpression.maximumLength else {
            throw .init(message: "This function is too long")
        }
        let conditions = firstCondition(in: text)
        guard let equals = text[..<(conditions ?? text.endIndex)]
            .firstIndex(where: { "=<>≤≥".contains($0) })
        else {
            let body = try tokenize(text[...], parameters)
            self = startsWithPair(body)
                ? try Self(pairs: body, definedBy: nil)
                : .function(try MathExpression(body: body, definedBy: nil))
            return
        }
        let left = text[..<equals]
        if text[equals] != "=" {
            guard conditions == nil else { throw .onlyFunctionsHaveConditions }
            self = .inequality(try MathInequality(
                left: left, signAndRight: text[equals...], parameters: parameters
            ))
            return
        }

        // `(x, y) = (cos(t), sin(t))` names the axes, not the curve.
        let namesAxes = left.filter { !$0.isWhitespace }.lowercased() == "(x,y)"
        let definition = namesAxes ? nil : try definition(from: left, parameters)
        // In `f(a) = a^2`, a is not the one with the slider.
        var parameters = parameters
        for name in [definition?.name, definition?.parameter] {
            if let name { parameters[name] = nil }
        }
        let right = try tokenize(text[text.index(after: equals)...], parameters)
        if startsWithPair(right) {
            self = try Self(pairs: right, definedBy: definition)
            return
        }
        if let definition, let slider = try SliderDefinition(body: right, definedBy: definition) {
            self = .slider(slider)
            return
        }
        if let definition, conditions != nil || !definition.isCircular(with: right) {
            self = definition.isPolar(with: right)
                ? .polar(try PolarFunction(body: right, definedBy: definition))
                : .function(try MathExpression(body: right, definedBy: definition))
        } else {
            guard conditions == nil else { throw .onlyFunctionsHaveConditions }
            let left = try tokenize(left, parameters)
            self = isInXAndY(distinctVariables(in: left + right))
                ? .relation(try MathRelation(left: left, right: right))
                : .equation(try MathEquation(left: left, right: right))
        }
    }

    private init(
        pairs body: [Token], definedBy definition: Definition?
    ) throws(MathExpression.ParseError) {
        var parser = Parser(tokens: body)
        let (pairs, condition) = try parser.parsePairs()
        guard let input = try inputVariable(of: body, definedBy: definition) else {
            guard condition == nil else { throw .onlyFunctionsHaveConditions }
            self = .points(try PointList(pairs: pairs, name: definition?.name))
            return
        }
        guard pairs.count == 1 else { throw .init(message: "Write each curve on its own line") }
        self = .parametric(ParametricFunction(
            pair: pairs[0], condition: condition, input: input, definedBy: definition
        ))
    }

    /// The letters that need a slider before something can be read, such as a and b in `ax + b`.
    /// Nothing if that isn't all that is wrong with it.
    static func missingParameters(in text: String, parameters: [String: Double]) -> [String] {
        let text = text.replacing(/theta/.ignoresCase(), with: "θ")
        guard text.utf8.count <= MathExpression.maximumLength else { return [] }
        var body = text[...], input: String?
        if let equals = text.firstIndex(of: "="),
           let definition = try? definition(from: text[..<equals], parameters) {
            body = text[text.index(after: equals)...]
            input = definition.parameter
        }
        let words = body.matches(of: /\p{L}+/).map(\.output)
            .filter { !conditionWords.union(elseWords).contains($0.lowercased()) }
            .map { distinctVariables(in: splitNames(in: $0, parameters)) }
        let compact = body.filter { !$0.isWhitespace }
        // Points don't need another variable, as in `(a, b)`.
        let isPair = compact.hasPrefix("(") && compact.contains(",")
        let letters = Set(words.joined().map { $0.lowercased() })
        guard let inputs = input.map({ [$0] }) ?? [["x", "y"], ["θ"], ["t"]].first(where: {
            !letters.isDisjoint(with: $0)
        }) ?? (isPair ? [] : nil) else { return [] }

        var missing: [String] = []
        for word in words {
            let others = word.filter { !inputs.contains(input == nil ? $0.lowercased() : $0) }
            // More than one in a word is more likely a misspelled name, such as `sn(x)`.
            guard others.count <= 1 else { return [] }
            guard let name = others.first, !missing.contains(name) else { continue }
            // `f(x)` means a function.
            guard SliderDefinition.canBeNamed(name),
                  !inputs.contains(where: { compact.contains("\(name)(\($0))") })
            else { return [] }
            missing.append(name)
        }
        let trial = parameters.merging(missing.map { ($0, 1) }) { value, _ in value }
        return (try? MathStatement(parsing: text, parameters: trial)) == nil ? [] : missing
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
    }

    /// The axis the function's input runs along.
    let inputAxis: Axis

    /// The function as written, with its left side filled in.
    let formula: MathFormula

    /// Where the parts of a piecewise function start and end.
    let ends: [PieceEnd]

    private let function: Function

    init(parsing text: String, parameters: [String: Double] = [:]) throws(ParseError) {
        guard case .function(let expression) = try MathStatement(
            parsing: text, parameters: parameters
        ) else {
            throw ParseError(message: "This isn’t a function")
        }
        self = expression
    }

    fileprivate init(body: [Token], definedBy definition: Definition?) throws(ParseError) {
        let input = try inputVariable(of: body, definedBy: definition)
        var parser = Parser(tokens: body)
        let syntax = try parser.parseFunction()
        function = compile(syntax)
        ends = pieceEnds(in: syntax)
        formula = if let definition {
            MathFormula(name: definition.name, parameter: definition.parameter, body: syntax)
        } else {
            MathFormula(name: "f", parameter: input ?? "x", body: syntax)
        }

        // The input runs across, except in `x = ` anything and in `f(y)`.
        let isSideways = formula.name.lowercased() == "x" || formula.parameter?.lowercased() == "y"
        inputAxis = isSideways ? .vertical : .horizontal
    }

    /// The straight line through all points with the same x or y.
    init(lineAt position: Double, on axis: Axis) {
        inputAxis = axis.other
        formula = MathFormula(
            name: axis == .horizontal ? "x" : "y", parameter: nil,
            body: .number(position, text: String(position))
        )
        ends = []
        function = { _, _ in position }
    }

    /// A best-fit line. Its formula has rounded numbers, which its values don't.
    init(_ line: LineFit) throws(ParseError) {
        formula = try MathExpression(parsing: line.text).formula
        inputAxis = .horizontal
        ends = []
        function = { x, _ in line.slope * x + line.intercept }
    }

    /// The function's value; NaN or infinite where it is undefined.
    func value(at input: Double) -> Double {
        function(input, 0)
    }

    /// The value of text without a variable, such as `pi/2`.
    static func constant(
        parsing text: String, parameters: [String: Double] = [:]
    ) throws(ParseError) -> Double {
        // The parser's own messages are about functions.
        guard let expression = try? MathExpression(parsing: text, parameters: parameters),
              !text.contains("="), !expression.formula.body.hasVariable else {
            throw .notANumber
        }
        return expression.value(at: 0)
    }

    struct ParseError: Error, Equatable {
        let message: String

        static let notANumber = ParseError(message: "Enter a number, like 2 or pi/2")
        fileprivate static let onlyFunctionsHaveConditions = ParseError(
            message: "Only functions can have conditions"
        )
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

    static let maximumTurnCount = 20

    private let function: MathExpression.Function

    fileprivate init(
        body: [Token], definedBy definition: Definition
    ) throws(MathExpression.ParseError) {
        var parser = Parser(tokens: body)
        let syntax = try parser.parseFunction()
        formula = MathFormula(name: definition.name, parameter: definition.parameter, body: syntax)
        let function = compile(syntax)
        self.function = function
        let limit = Double(2 * Self.maximumTurnCount) * .pi
        let start = (boundaries(in: syntax).min() ?? 0).clamped(to: -limit...0)
        let angles = start...Double(Self.halfTurnCount { function($0, 0) }) * .pi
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
    private static func halfTurnCount(of radius: (Double) -> Double) -> Int {
        let maximum = 2 * maximumTurnCount
        return (1..<maximum).first { count in
            repeats(
                radius, after: Double(count) * .pi, in: 0...Double(maximum) * .pi,
                isOpposite: !count.isMultiple(of: 2)
            )
        } ?? maximum
    }

    static func == (first: PolarFunction, second: PolarFunction) -> Bool {
        first.formula == second.formula
    }
}

/// Whether a function has the same values again after a while, or else the opposite ones.
private nonisolated func repeats(
    _ function: (Double) -> Double, after period: Double, in range: ClosedRange<Double>,
    isOpposite: Bool = false
) -> Bool {
    (0..<200).allSatisfy { index in
        // Irregular enough to stay clear of poles.
        let part = (Double(index) + 0.3819) / 200
        let input = range.lowerBound + part * (range.upperBound - range.lowerBound)
        let value = function(input), other = function(input + period)
        guard value.isFinite, other.isFinite else { return value.isFinite == other.isFinite }
        let expected = isOpposite ? -value : value
        return abs(other - expected) <= 1e-6 * max(abs(value), min(1, abs(other)))
    }
}

/// A curve with a function for each coordinate, such as `(cos(t), sin(t))`.
nonisolated struct ParametricFunction: ParametricCurve {
    let name: String?
    let parameter: String?
    let pair: MathPair
    let condition: MathCondition?

    let inputName: String

    /// Goes around once if the curve repeats, and otherwise from −100 to 100. A condition can make
    /// it shorter or longer.
    let inputs: ClosedRange<Double>
    let endPoints: [CurveEnd]

    private static let limit = 100.0
    private static let maximumPeriod = 40

    private let xFunction: MathExpression.Function
    private let yFunction: MathExpression.Function

    fileprivate init(
        pair: MathPair, condition: MathCondition?, input: String, definedBy definition: Definition?
    ) {
        name = definition?.name
        parameter = definition?.parameter
        self.pair = pair
        self.condition = condition
        inputName = input

        // Undefined where the condition isn't true.
        func limited(_ syntax: MathSyntax) -> MathSyntax {
            condition == nil ? syntax : .pieces([MathPiece(value: syntax, condition: condition)])
        }
        let x = compile(limited(pair.x)), y = compile(limited(pair.y))
        xFunction = x
        yFunction = y
        inputs = condition.map(Self.inputs(for:))
            ?? Self.period(of: { x($0, 0) }, { y($0, 0) }).map { 0...$0 }
            ?? -Self.limit...Self.limit

        let freeY = compile(pair.y)
        endPoints = pieceEnds(in: limited(pair.x)).compactMap { end in
            let y = freeY(end.input, 0)
            guard y.isFinite else { return nil }
            return CurveEnd(point: CGPoint(x: end.value, y: y), isIncluded: end.isIncluded)
        }.withoutClosedOnes
    }

    func point(at input: Double) -> CGPoint {
        CGPoint(x: xFunction(input, 0), y: yFunction(input, 0))
    }

    /// The shortest of the usual periods: whole numbers, and multiples of π.
    private static func period(
        of x: (Double) -> Double, _ y: (Double) -> Double
    ) -> Double? {
        let numbers = (1...maximumPeriod).map(Double.init)
        return (numbers + numbers.map { $0 * .pi }).sorted().first { period in
            repeats(x, after: period, in: -limit...limit)
                && repeats(y, after: period, in: -limit...limit)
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
        first.pair == second.pair && first.condition == second.condition
    }
}

/// One or more points, such as `(2, 3)`.
nonisolated struct PointList: Sendable {
    let name: String?
    let pairs: [MathPair]
    let points: [CGPoint]

    fileprivate init(pairs: [MathPair], name: String?) throws(MathExpression.ParseError) {
        self.name = name
        self.pairs = pairs
        points = pairs.map { CGPoint(x: compile($0.x)(0, 0), y: compile($0.y)(0, 0)) }
        guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else {
            throw .init(message: "A coordinate is undefined")
        }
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

    /// Not letters that already mean a coordinate.
    static func canBeNamed(_ name: String) -> Bool {
        name.count == 1 && !["x", "y", "r", "θ"].contains(name.lowercased())
    }

    /// Nothing for functions such as `a = 2x`, or `a = 2 for x < 3`.
    fileprivate init?(
        body: [Token], definedBy definition: Definition
    ) throws(MathExpression.ParseError) {
        guard definition.parameter == nil, Self.canBeNamed(definition.name) else { return nil }
        let end = body.firstIndex { token in
            if case .keyword = token { true } else { token == .symbol("{") }
        } ?? body.endIndex
        guard end > 0, distinctVariables(in: Array(body[..<end])).isEmpty,
              distinctVariables(in: Array(body[end...])).allSatisfy({ $0 == definition.name })
        else { return nil }

        var parser = Parser(tokens: body)
        let (syntax, condition) = try parser.parseSlider()
        name = definition.name
        self.syntax = syntax
        self.condition = condition
        value = compile(syntax)(0, 0) + 0
        let isNumber = !body.contains { if case .parameter = $0 { true } else { false } }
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
        let magnitude = pow(10, floor(log10(size)))
        let limit = ([1.0, 2, 5].first { $0 * magnitude >= size } ?? 10) * magnitude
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
        var number = String(format: "%.\(max(0, -Int(exponent)))f", rounded)
        if number.contains(".") {
            while number.hasSuffix("0") { number.removeLast() }
            if number.hasSuffix(".") { number.removeLast() }
        }
        if number == "-0" { number = "0" }
        let condition = firstCondition(in: text).map { " " + text[$0...] } ?? ""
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
        var leftParser = Parser(tokens: left), rightParser = Parser(tokens: right)
        self.left = try leftParser.parse()
        self.right = try rightParser.parse()
        let variables = distinctVariables(in: left + right)
        guard let variable = variables.first else {
            throw .init(message: "An equation needs a variable, like x")
        }
        guard Set(variables.map { $0.lowercased() }) != ["r", "θ"] else {
            throw .init(message: "Write polar curves like r = 2cos(θ)")
        }
        guard variables.count == 1 else {
            let names = variables.formatted(.list(type: .and))
            throw .init(message: "Use only x and y, not \(names)")
        }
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

    private let leftFunction: MathExpression.Function
    private let rightFunction: MathExpression.Function

    fileprivate init(left: [Token], right: [Token]) throws(MathExpression.ParseError) {
        var leftParser = Parser(tokens: left), rightParser = Parser(tokens: right)
        self.left = try leftParser.parse()
        self.right = try rightParser.parse()
        // A square is never negative, which would make its zeros hard to find.
        var (leftSide, rightSide) = (self.left, self.right)
        if rightSide.isZero { leftSide = leftSide.withSameZeros }
        if leftSide.isZero { rightSide = rightSide.withSameZeros }
        leftFunction = compile(leftSide, hasY: true)
        rightFunction = compile(rightSide, hasY: true)
    }

    /// Where the sides of an inequality are equal, or change places.
    fileprivate init(between left: MathSyntax, and right: MathSyntax) {
        self.left = left
        self.right = right
        leftFunction = compile(left, hasY: true)
        rightFunction = compile(right, hasY: true)
    }

    /// Zero where the equation is true.
    func difference(at point: CGPoint) -> Double {
        leftFunction(point.x, point.y) - rightFunction(point.x, point.y)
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
    typealias Sign = MathSign

    let left: MathSyntax
    let sign: Sign
    let right: MathSyntax

    /// Whether the points where both sides are equal don't count.
    var isStrict: Bool { sign == .less || sign == .greater }

    /// The difference of this is negative where a strict inequality is true, and zero or positive
    /// where another one is.
    let boundary: MathRelation

    fileprivate init(
        left: Substring, signAndRight text: Substring, parameters: [String: Double]
    ) throws(MathExpression.ParseError) {
        var rest = text
        let symbol = rest.removeFirst()
        let hasEquals = rest.first == "="
        if hasEquals { rest.removeFirst() }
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

        let (leftTokens, rightTokens) = (
            try tokenize(left, parameters), try tokenize(rest, parameters)
        )
        var leftParser = Parser(tokens: leftTokens), rightParser = Parser(tokens: rightTokens)
        self.left = try leftParser.parse()
        self.right = try rightParser.parse()
        let variables = distinctVariables(in: leftTokens + rightTokens)
        guard !variables.isEmpty else {
            throw .init(message: "An inequality needs a variable, like x")
        }
        guard variables.count == 1 || isInXAndY(variables) else {
            let names = variables.formatted(.list(type: .and))
            throw .init(message: "Use only x and y, not \(names)")
        }
        boundary = sign == .less || sign == .greaterOrEqual
            ? MathRelation(between: self.left, and: self.right)
            : MathRelation(between: self.right, and: self.left)
    }
}

private nonisolated extension MathSyntax {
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

// MARK: - Names

private nonisolated let constants: [String: Double] = [
    "pi": .pi, "π": .pi, "tau": 2 * .pi, "τ": 2 * .pi, "e": M_E,
]

private nonisolated let functions: [String: @Sendable (Double) -> Double] = [
    "sin": { sin($0) }, "cos": { cos($0) }, "tan": { tan($0) },
    "sec": { 1 / cos($0) }, "csc": { 1 / sin($0) }, "cot": { 1 / tan($0) },
    "asin": { asin($0) }, "acos": { acos($0) }, "atan": { atan($0) },
    "arcsin": { asin($0) }, "arccos": { acos($0) }, "arctan": { atan($0) },
    "sinh": { sinh($0) }, "cosh": { cosh($0) }, "tanh": { tanh($0) },
    "sqrt": { sqrt($0) }, "cbrt": { cbrt($0) }, "exp": { exp($0) },
    "ln": { log($0) }, "log": { log10($0) }, "log10": { log10($0) }, "log2": { log2($0) },
    "abs": { abs($0) }, "floor": { floor($0) }, "ceil": { ceil($0) }, "round": { $0.rounded() },
    "sign": { $0 > 0 ? 1 : $0 < 0 ? -1 : $0 },
]

/// Longest first, so `sinh` wins over `sin` and `exp` over `e`.
private nonisolated let knownNames = (Array(constants.keys) + functions.keys)
    .sorted { $0.count > $1.count }

// MARK: - Tokens

private nonisolated enum Token: Equatable {
    case number(Double, text: String)
    case constant(String)
    case variable(String)
    case parameter(String, value: Double)
    case function(String)
    /// `for`, `if`, `otherwise` or `else`.
    case keyword(String)
    case symbol(Character)

    var description: String {
        switch self {
        case .number(let value, _): value.formatted()
        case .constant(let name), .variable(let name), .parameter(let name, _),
             .function(let name), .keyword(let name):
            name
        case .symbol(let symbol): String(symbol)
        }
    }
}

private nonisolated let conditionWords: Set = ["for", "if"]
private nonisolated let elseWords: Set = ["otherwise", "else"]

/// Where the conditions of a piecewise function start, such as `for x < 3` or `{x < 3}`.
private nonisolated func firstCondition(in text: String) -> String.Index? {
    text.matches(of: /\{|\p{L}+/).first {
        $0.output == "{" || conditionWords.contains($0.output.lowercased())
    }?.range.lowerBound
}

/// What a function is called, and its parameter when written as `f(t)`.
private nonisolated struct Definition {
    let name: String
    let parameter: String?

    /// Whether the name is a variable of its own body, which makes `x = cos(x)` an equation.
    func isCircular(with body: [Token]) -> Bool {
        let variables = distinctVariables(in: body)
        return parameter == nil && variables.contains(name)
            && (variables.count == 1 || isInXAndY(variables))
    }

    /// Whether it is a distance from the origin, at an angle called θ.
    func isPolar(with body: [Token]) -> Bool {
        name.lowercased() == "r"
            && ([parameter].compactMap(\.self) + distinctVariables(in: body))
                .allSatisfy { $0.lowercased() == "θ" }
    }
}

/// Reads the left side of `z = t` or `f(t) = t^2`. Nothing if it isn't the name of a function.
private nonisolated func definition(
    from left: Substring, _ parameters: [String: Double]
) throws(MathExpression.ParseError) -> Definition? {
    let text = left.filter { !$0.isWhitespace }
    // Not \d, which includes ².
    guard let match = text.wholeMatch(of: /(\p{L}[\p{L}0-9_]*)(?:\((\p{L})\))?/) else { return nil }
    let definition = Definition(name: String(match.1), parameter: match.2.map(String.init))
    if isCalculation(left, readAs: definition, parameters) { return nil }
    for name in [definition.name, definition.parameter].compactMap(\.self)
    where knownNames.contains(name) {
        throw .init(message: "“\(name)” already has a meaning")
    }
    return definition
}

/// Whether something that could be a name is math, like `sin(x)`, `sin t`, `pix` or `sinx`.
/// Names such as `cost` and `speed` also have known names in them, or letters that could be
/// variables.
private nonisolated func isCalculation(
    _ left: Substring, readAs definition: Definition, _ parameters: [String: Double]
) -> Bool {
    let words = left.split { !$0.isLetter && !$0.isNumber }
    if words.count > 1, words.contains(where: { functions[$0.lowercased()] != nil }) { return true }

    let tokens = splitNames(in: definition.name[...], parameters)
    let variables = distinctVariables(in: tokens).map { $0.lowercased() }
    if let parameter = definition.parameter {
        // `xsin(x)`
        guard case .function = tokens.last else { return false }
        return variables.allSatisfy { $0 == parameter.lowercased() }
    }
    return tokens.count > 1 && !variables.isEmpty
        && variables.allSatisfy { ["x", "y", "θ"].contains($0) }
}

/// Splits letters that were run together, as in `xsin` or `pit`. Letters that aren't part of a
/// known name are variables. Capitals only matter for single letters, so `Sin` works and `E` is
/// free to use.
private nonisolated func splitNames(
    in word: Substring, _ parameters: [String: Double]
) -> [Token] {
    var tokens: [Token] = []
    var rest = word
    while let letter = rest.first {
        let known = knownNames.first { name in
            name.count == 1 ? rest.hasPrefix(name) : rest.lowercased().hasPrefix(name)
        }
        if let known {
            tokens.append(constants[known] == nil ? .function(known) : .constant(known))
            rest.removeFirst(known.count)
        } else {
            let name = String(letter)
            tokens.append(parameters[name].map { .parameter(name, value: $0) } ?? .variable(name))
            rest.removeFirst()
        }
    }
    return tokens
}

/// In order of appearance.
private nonisolated func distinctVariables(in tokens: [Token]) -> [String] {
    var variables: [String] = []
    for case .variable(let name) in tokens where !variables.contains(name) {
        variables.append(name)
    }
    return variables
}

/// Whether there are two variables, and those are x and y.
private nonisolated func isInXAndY(_ variables: [String]) -> Bool {
    Set(variables.map { $0.lowercased() }) == ["x", "y"]
}

/// The one variable the function depends on, or nil for a constant such as `z = 5`.
private nonisolated func inputVariable(
    of tokens: [Token], definedBy definition: Definition?
) throws(MathExpression.ParseError) -> String? {
    let variables = distinctVariables(in: tokens)
    if let name = definition?.name, variables.contains(name) {
        throw .init(message: "“\(name)” can’t be defined using itself")
    }
    if let parameter = definition?.parameter,
       let other = variables.first(where: { $0 != parameter }) {
        throw .init(message: "Unknown variable “\(other)”")
    }
    guard variables.count <= 1 else {
        throw .init(message: "Use one variable, not \(variables.formatted(.list(type: .and)))")
    }
    return definition?.parameter ?? variables.first
}

/// Whether there is a comma inside of the first parentheses, as in `(2, 3)`.
private nonisolated func startsWithPair(_ tokens: [Token]) -> Bool {
    guard tokens.first == .symbol("(") else { return false }
    var depth = 0
    for token in tokens {
        switch token {
        case .symbol("("): depth += 1
        case .symbol(")"): depth -= 1
        case .symbol(",") where depth == 1: return true
        default: break
        }
        if depth == 0 { return false }
    }
    return false
}

private nonisolated func tokenize(
    _ text: Substring, _ parameters: [String: Double]
) throws(MathExpression.ParseError) -> [Token] {
    var tokens: [Token] = []
    var rest = text

    while let character = rest.first {
        switch character {
        case _ where character.isWhitespace:
            rest.removeFirst()

        case "0"..."9", ".":
            let digits = rest.prefix { ("0"..."9").contains($0) || $0 == "." }
            guard let value = Double(digits) else {
                throw .init(message: "“\(digits)” isn’t a number")
            }
            tokens.append(.number(value, text: String(digits)))
            rest.removeFirst(digits.count)

        case _ where character.isLetter:
            let word = rest.prefix { $0.isLetter }
            if conditionWords.union(elseWords).contains(word.lowercased()) {
                tokens.append(.keyword(word.lowercased()))
                rest.removeFirst(word.count)
                continue
            }
            let names = splitNames(in: word, parameters)
            let variables = distinctVariables(in: names)
            guard variables.count <= 1 || isInXAndY(variables) else {
                throw .init(message: "Unknown name “\(word)”")
            }
            tokens += names
            rest.removeFirst(word.count)
            // `log10` and `log2` are the only names with digits in them.
            let base = rest.prefix { $0.isNumber }
            if names.last == .function("log"), base == "10" || base == "2" {
                tokens[tokens.count - 1] = .function("log" + base)
                rest.removeFirst(base.count)
            }

        default:
            switch character {
            case "+", "-", "*", "/", "^", "(", ")": tokens.append(.symbol(character))
            case "−", "–", "—": tokens.append(.symbol("-"))
            case "×", "·", "⋅": tokens.append(.symbol("*"))
            case "÷": tokens.append(.symbol("/"))
            case "²": tokens += [.symbol("^"), .number(2, text: "2")]
            case "³": tokens += [.symbol("^"), .number(3, text: "3")]
            case "<" where rest.dropFirst().first == "=":
                tokens.append(.symbol("≤"))
                rest.removeFirst()
            case ">" where rest.dropFirst().first == "=":
                tokens.append(.symbol("≥"))
                rest.removeFirst()
            case "<", ">", "≤", "≥", "=", "{", "}", ",", ":": tokens.append(.symbol(character))
            case ";": tokens.append(.symbol(","))
            case "√": tokens.append(.function("sqrt"))
            case "∛": tokens.append(.function("cbrt"))
            default: throw .init(message: "Unexpected “\(character)”")
            }
            rest.removeFirst()
        }
    }
    return tokens
}

// MARK: - Parser

/// Recursive descent, loosest binding first:
///
///     function  = piece ("," piece)* | "{" case ("," case)* "}"
///     piece     = sum (("for" | "if") condition | "{" condition "}" | "otherwise")?
///     case      = condition ":" sum | sum
///     pairs     = pair ("," pair)* ("for" condition | "{" condition "}")?
///     pair      = "(" sum "," sum ")"
///     condition = sum (("<" | ">" | "≤" | "≥" | "=") sum)+
///     sum     = product (("+" | "-") product)*
///     product = unary (("*" | "/") unary | power)*      a bare power multiplies implicitly
///     unary   = ("+" | "-") unary | power
///     power   = primary ("^" unary)?
///     primary = number | constant | variable | "(" sum ")" | function call
private nonisolated struct Parser {
    typealias ParseError = MathExpression.ParseError

    let tokens: [Token]
    var position = 0

    init(tokens: [Token]) {
        self.tokens = tokens
    }

    private var next: Token? {
        position < tokens.count ? tokens[position] : nil
    }

    private mutating func consume(_ symbol: Character) -> Bool {
        guard next == .symbol(symbol) else { return false }
        position += 1
        return true
    }

    private var unexpected: ParseError {
        guard let next else { return ParseError(message: "This function is incomplete") }
        return ParseError(message: "Unexpected “\(next.description)”")
    }

    mutating func parse() throws(ParseError) -> MathSyntax {
        let result = try sum()
        guard next == nil else { throw unexpected }
        return result
    }

    /// Something that may have conditions, such as `-x for x < 0, x^2 for x >= 0`.
    mutating func parseFunction() throws(ParseError) -> MathSyntax {
        let isInBraces = consume("{")
        var pieces: [MathPiece] = []
        repeat {
            if let last = pieces.last, last.condition == nil {
                throw ParseError(message: "Only the last part can go without a condition")
            }
            pieces.append(isInBraces ? try pieceInBraces() : try piece())
        } while consume(",")
        if isInBraces, !consume("}") {
            throw next == nil ? ParseError(message: "Missing “}”") : unexpected
        }
        guard next == nil else { throw unexpected }
        if pieces.count == 1, pieces[0].condition == nil { return pieces[0].value }
        return .pieces(pieces)
    }

    private mutating func piece() throws(ParseError) -> MathPiece {
        let value = try sum()
        if case .keyword(let word) = next, elseWords.contains(word) {
            position += 1
            return MathPiece(value: value, condition: nil)
        }
        return MathPiece(value: value, condition: try conditionAfterValue())
    }

    private mutating func conditionAfterValue() throws(ParseError) -> MathCondition? {
        if case .keyword(let word) = next, conditionWords.contains(word) {
            position += 1
            return try condition()
        }
        guard consume("{") else { return nil }
        let condition = try condition()
        guard consume("}") else {
            throw next == nil ? ParseError(message: "Missing “}”") : unexpected
        }
        return condition
    }

    /// A number that may have a condition.
    mutating func parseSlider() throws(ParseError) -> (value: MathSyntax, range: MathCondition?) {
        let value = try sum()
        let condition = try conditionAfterValue()
        guard next == nil else { throw unexpected }
        return (value, condition)
    }

    /// Points, or a curve that may have a condition.
    mutating func parsePairs() throws(ParseError) -> (pairs: [MathPair], condition: MathCondition?) {
        var pairs: [MathPair] = []
        repeat {
            guard consume("(") else { throw unexpected }
            let x = try sum()
            guard consume(",") else { throw unexpected }
            let y = try sum()
            guard next != .symbol(",") else {
                throw ParseError(message: "Points have two coordinates, like (2, 3)")
            }
            guard consume(")") else {
                throw next == nil ? ParseError(message: "Missing “)”") : unexpected
            }
            pairs.append(MathPair(x: x, y: y))
        } while consume(",")
        let condition = try conditionAfterValue()
        guard next == nil else { throw unexpected }
        return (pairs, condition)
    }

    /// As in `{x < 0: -x, x^2}`, with the condition first.
    private mutating func pieceInBraces() throws(ParseError) -> MathPiece {
        let first = try sum()
        guard sign != nil || next == .symbol(":") else {
            return MathPiece(value: first, condition: nil)
        }
        let condition = try condition(startingWith: first)
        guard consume(":") else {
            throw next == nil ? ParseError(message: "Missing “:” after the condition") : unexpected
        }
        return MathPiece(value: try sum(), condition: condition)
    }

    private var sign: MathSign? {
        guard case .symbol(let symbol) = next else { return nil }
        return MathSign(rawValue: String(symbol))
    }

    private mutating func condition(
        startingWith first: MathSyntax? = nil
    ) throws(ParseError) -> MathCondition {
        let first = if let first { first } else { try sum() }
        var sides = [first], signs: [MathSign] = []
        while let sign {
            position += 1
            signs.append(sign)
            sides.append(try sum())
        }
        guard !signs.isEmpty else { throw ParseError(message: "Write conditions like x < 3") }
        return MathCondition(sides: sides, signs: signs)
    }

    private mutating func sum() throws(ParseError) -> MathSyntax {
        var left = try product()
        while true {
            if consume("+") {
                left = .sum(left, try product())
            } else if consume("-") {
                left = .difference(left, try product())
            } else {
                return left
            }
        }
    }

    private mutating func product() throws(ParseError) -> MathSyntax {
        var left = try unary()
        while true {
            if consume("*") {
                left = .product(left, try unary(), isExplicit: true)
            } else if consume("/") {
                left = .quotient(left, try unary())
            } else if startsImplicitFactor(allowingFunctions: true) {
                left = .product(left, try power(), isExplicit: false)
            } else {
                return left
            }
        }
    }

    /// Digits can't follow directly (`x 2`), as that is more likely a typo than a product.
    private func startsImplicitFactor(allowingFunctions: Bool) -> Bool {
        switch next {
        case .variable, .parameter, .constant, .symbol("("): true
        case .function: allowingFunctions
        default: false
        }
    }

    private mutating func unary() throws(ParseError) -> MathSyntax {
        if consume("-") {
            return .negative(try unary())
        }
        if consume("+") {
            return .positive(try unary())
        }
        return try power()
    }

    private mutating func power() throws(ParseError) -> MathSyntax {
        let base = try primary()
        guard consume("^") else { return base }
        return .power(base, try unary())
    }

    private mutating func primary() throws(ParseError) -> MathSyntax {
        switch next {
        case .number(let value, let text):
            position += 1
            return .number(value, text: text)
        case .constant(let name):
            position += 1
            return .constant(name)
        case .variable(let name):
            position += 1
            return .variable(name)
        case .parameter(let name, let value):
            position += 1
            return .parameter(name, value: value)
        case .symbol("("):
            return try parenthesized()
        case .function(let name):
            position += 1
            return try call(to: name)
        default:
            throw unexpected
        }
    }

    private mutating func parenthesized() throws(ParseError) -> MathSyntax {
        guard consume("(") else { throw unexpected }
        let result = try sum()
        guard consume(")") else {
            throw next == nil ? ParseError(message: "Missing “)”") : unexpected
        }
        return .parentheses(result)
    }

    /// Handles `sin(x)`, `sin 2x` and `sin^2(x)`.
    private mutating func call(to name: String) throws(ParseError) -> MathSyntax {
        var exponent: MathSyntax?
        if consume("^") {
            guard case .number(let value, let text) = next else {
                throw ParseError(message: "Write powers as \(name)(x)^n")
            }
            position += 1
            exponent = .number(value, text: text)
        }

        let argument = next == .symbol("(") ? try parenthesized() : try bareArgument()
        return .call(name, power: exponent, argument: argument)
    }

    /// Without parentheses, the argument is the product up to the next operator or function,
    /// so `sin 2x cos x` means `sin(2x) · cos(x)`.
    private mutating func bareArgument() throws(ParseError) -> MathSyntax {
        var left = try unary()
        while startsImplicitFactor(allowingFunctions: false) {
            left = .product(left, try power(), isExplicit: false)
        }
        return left
    }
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
        let value = constants[name]!
        return { _, _ in value }
    case .variable(let name):
        if hasY && name.lowercased() == "y" { return { _, y in y } }
        return { x, _ in x }
    case .parameter(_, let value):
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
        let function = functions[name]!, argument = compile(argument, hasY: hasY)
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
