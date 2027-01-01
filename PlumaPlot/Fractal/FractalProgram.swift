//
//  FractalProgram.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// A formula for the next z as a list of steps, which the processor goes through one by one, and the
/// graphics chip gets as a shader.
nonisolated struct FractalProgram: Hashable, Sendable {
    /// Refers to values by index: 0 is z, 1 is c, and 2 is the result of the first step.
    enum Step: Hashable, Sendable {
        case constant(Complex)
        case add(Int, Int)
        case subtract(Int, Int)
        case multiply(Int, Int)
        case square(Int)
        case divide(Int, Int)
        case negate(Int)
        case conjugate(Int)
        case real(Int)
        case imaginary(Int)
        case absolute(Int)
        /// For numbers known to have no imaginary part.
        case absoluteReal(Int)
        case squareRoot(Int)
        case exponential(Int)
        case logarithm(Int)
        case power(Int, Int)
        case sine(Int)
        case cosine(Int)
        case tangent(Int)

        /// Whether it is not one of the functions, which lose more digits on the graphics chip, and take
        /// it a lot longer.
        var isBasic: Bool {
            switch self {
            case .exponential, .logarithm, .power, .sine, .cosine, .tangent: false
            default: true
            }
        }
    }

    let steps: [Step]
    /// The index of the value that is the next z.
    let result: Int

    /// Whether it has no functions such as sine.
    var isBasic: Bool { steps.allSatisfy(\.isBasic) }

    /// Whether values stay small enough for single precision, except on the way out.
    private(set) var fitsSinglePrecision = false

    /// What far away values are multiplied with in each step, if that brings them closer from everywhere.
    /// No point gets away then, as with Newton's method, so what counts is where they settle, and when.
    /// Missing for others.
    private(set) var settlingFactor: Double?

    /// As a power of 2. From there on, the graphics chip only uses the factor.
    static let farAway = 38.0

    init(_ syntax: MathSyntax) {
        var builder = Builder()
        result = builder.index(of: builder.compile(syntax))
        steps = builder.steps
        settlingFactor = findSettlingFactor()
        // Points that settle can come back from far away.
        fitsSinglePrecision = fitsSinglePrecision(largest: settlingFactor == nil ? 8 : Self.farAway)
    }

    private func findSettlingFactor() -> Double? {
        var factor: Double?
        for c in [Complex.zero, Complex(re: 1, im: 0), Complex(re: -0.7, im: 0.4)] {
            for direction in 0..<8 {
                let angle = Double(direction) * .pi / 4 + 0.1
                let z = Complex(re: 1e8 * cos(angle), im: 1e8 * sin(angle))
                let share = value(z: z, c: c) / z
                // For Newton's method it is 1/2 for two roots, 2/3 for three, and so on.
                guard abs(share.im) < 1e-6, (0.4..<0.99).contains(share.re),
                      abs(share.re - (factor ?? share.re)) < 1e-6 else { return nil }
                factor = factor ?? share.re
            }
        }
        return factor
    }

    /// Too large numbers aren't numbers anymore on the graphics chip. That is fine for points that escape,
    /// but not if something makes them small again, like the division in `1/z^20`.
    /// - Parameter largest: How large z can get, as a power of 2.
    private func fitsSinglePrecision(largest: Double) -> Bool {
        // The same for each value. c is within a million.
        var sizes = [largest, 20]
        for step in steps {
            // What is only added and multiplied stays large.
            let (operands, size): ([Int], Double) = switch step {
            case .constant(let value): ([], max(0, log2(hypot(value.re, value.im))))
            case .add(let a, let b), .subtract(let a, let b): ([], max(sizes[a], sizes[b]) + 1)
            case .multiply(let a, let b): ([], sizes[a] + sizes[b])
            case .square(let a): ([], 2 * sizes[a])
            case .negate(let a), .conjugate(let a), .real(let a), .imaginary(let a), .absoluteReal(let a):
                ([], sizes[a])
            case .absolute(let a): ([a], sizes[a])
            case .squareRoot(let a): ([a], sizes[a] / 2)
            case .logarithm(let a): ([a], 8)
            // Unless they are close to a pole, where they escape.
            case .divide(let a, let b): ([a, b], sizes[a] + 20)
            case .tangent(let a): ([a], 20)
            case .exponential(let a), .sine(let a), .cosine(let a): ([a], exp2(sizes[a]) / log(2))
            case .power(let a, let b): ([a, b], exp2(sizes[b]) * max(8, sizes[a]))
            }
            guard operands.allSatisfy({ sizes[$0] <= 120 }) else { return false }
            sizes.append(size)
        }
        return true
    }

    // MARK: Calculating

    func value(z: Complex, c: Complex) -> Complex {
        Self.value(z: z, c: c, steps: steps, result: result)
    }

    /// Doesn't capture the program, which the cores would wait for each other to count without optimization.
    private static func value(z: Complex, c: Complex, steps: [Step], result: Int) -> Complex {
        withUnsafeTemporaryAllocation(of: Complex.self, capacity: steps.count + 2) { values in
            values[0] = z
            values[1] = c
            return steps.withUnsafeBufferPointer { run($0, values, result: result) }
        }
    }

    @inline(__always) private static func run(
        _ steps: UnsafeBufferPointer<Step>, _ values: UnsafeMutableBufferPointer<Complex>, result: Int
    ) -> Complex {
        var index = 0
        while index < steps.count {
            values[index + 2] = steps[index].value(from: values)
            index += 1
        }
        return values[result]
    }

    /// Like `FractalSet.escape`, which has more explanations, but for any formula.
    func escape(from start: Complex, c: Complex, steps limit: Int) -> FractalEscape? {
        let settles = settlingFactor != nil
        return withUnsafeTemporaryAllocation(of: Complex.self, capacity: steps.count + 2) { values in
            steps.withUnsafeBufferPointer { steps in
                values[1] = c
                var z = start, earlier = start
                var nextCheckpoint = 8
                // The squared distance from the origin. If points settle, how many times it fits into
                // 1 is that of the last step, which grows the same way.
                var progress = settles ? 0 : z.sizeSquared
                var last = 0.0
                var step = 0
                while step < limit {
                    // Also if it isn't a number.
                    if !(progress <= 65536) {
                        // How far the last step went beyond that, with a level of 4.
                        let level = Self.level(progress)
                        return FractalEscape(
                            time: Double(step) + 1 - (level - 4) / (level - min(4, Self.level(last))),
                            turn: settles ? z.turn : 0
                        )
                    }
                    last = progress
                    values[0] = z
                    let next = Self.run(steps, values, result: result)
                    progress = settles ? 1 / (next - z).sizeSquared : next.sizeSquared
                    z = next
                    if z == earlier, progress <= 65536 { return nil }
                    if step == nextCheckpoint {
                        earlier = z
                        nextCheckpoint *= 2
                    }
                    step += 1
                }
                return nil
            }
        }
    }

    /// How far a value is on a scale of log log, on which powers take steps of the same length. Limited
    /// to what single precision can tell, so that the graphics chip gets the same.
    private static func level(_ distanceSquared: Double) -> Double {
        distanceSquared.isNaN ? log2(120) : log2(min(120, max(1, log2(distanceSquared))))
    }
}

nonisolated private extension FractalProgram.Step {
    @inline(__always) func value(from values: UnsafeMutableBufferPointer<Complex>) -> Complex {
        switch self {
        case .constant(let value): value
        case .add(let a, let b): values[a] + values[b]
        case .subtract(let a, let b): values[a] - values[b]
        case .multiply(let a, let b): values[a] * values[b]
        case .square(let a): values[a].squared
        case .divide(let a, let b): values[a] / values[b]
        case .negate(let a): Complex(re: -values[a].re, im: -values[a].im)
        case .conjugate(let a): Complex(re: values[a].re, im: -values[a].im)
        case .real(let a): Complex(re: values[a].re, im: 0)
        case .imaginary(let a): Complex(re: values[a].im, im: 0)
        case .absolute(let a): Complex(re: hypot(values[a].re, values[a].im), im: 0)
        case .absoluteReal(let a): Complex(re: abs(values[a].re), im: 0)
        case .squareRoot(let a): values[a].squareRoot
        case .exponential(let a): values[a].exponential
        case .logarithm(let a): values[a].logarithm
        case .power(let a, let b): values[a].power(values[b])
        case .sine(let a): values[a].sine
        case .cosine(let a): values[a].cosine
        case .tangent(let a): values[a].tangent
        }
    }
}

// MARK: - Complex numbers

/// Roots, logarithms and powers have their principal value.
nonisolated private extension Complex {
    static func + (a: Complex, b: Complex) -> Complex { Complex(re: a.re + b.re, im: a.im + b.im) }
    static func - (a: Complex, b: Complex) -> Complex { Complex(re: a.re - b.re, im: a.im - b.im) }

    static func * (a: Complex, b: Complex) -> Complex {
        Complex(re: a.re * b.re - a.im * b.im, im: a.re * b.im + a.im * b.re)
    }

    static func / (a: Complex, b: Complex) -> Complex {
        // Exact for real numbers.
        if b.im == 0 { return Complex(re: a.re / b.re, im: a.im / b.re) }
        let size = b.re * b.re + b.im * b.im
        return Complex(
            re: (a.re * b.re + a.im * b.im) / size, im: (a.im * b.re - a.re * b.im) / size
        )
    }

    var sizeSquared: Double { re * re + im * im }

    /// The angle around the origin, from 0 to 1.
    var turn: Double {
        let turn = atan2(im, re) / (2 * .pi)
        // A little below 0 can be rounded to 1. At a pole, it isn't a number.
        return turn.isNaN ? 0 : turn < 0 ? turn + 1 : turn
    }

    var squared: Complex { Complex(re: re * re - im * im, im: 2 * re * im) }

    var squareRoot: Complex {
        let larger = ((hypot(re, im) + abs(re)) / 2).squareRoot()
        if larger == 0 { return .zero }
        let smaller = abs(im) / (2 * larger)
        return re >= 0
            ? Complex(re: larger, im: im < 0 ? -smaller : smaller)
            : Complex(re: smaller, im: im < 0 ? -larger : larger)
    }

    var exponential: Complex {
        let size = exp(re)
        return im == 0 ? Complex(re: size, im: 0) : Complex(re: size * cos(im), im: size * sin(im))
    }

    var logarithm: Complex {
        // Negating a real number gives an imaginary part of −0, which would be on the other side.
        Complex(re: log(hypot(re, im)), im: atan2(im == 0 ? 0 : im, re))
    }

    func power(_ exponent: Complex) -> Complex {
        if exponent.re == 0, exponent.im == 0 { return Complex(re: 1, im: 0) }
        if re == 0, im == 0, exponent.re > 0 { return self }
        return (exponent * logarithm).exponential
    }

    var sine: Complex { Complex(re: sin(re) * cosh(im), im: cos(re) * sinh(im)) }
    var cosine: Complex { Complex(re: cos(re) * cosh(im), im: -sin(re) * sinh(im)) }

    var tangent: Complex {
        // From there on it is ±i, and larger numbers would be too large for single precision.
        let height = 2 * min(20, max(-20, im))
        let size = cos(2 * re) + cosh(height)
        return Complex(re: sin(2 * re) / size, im: sinh(height) / size)
    }
}

// MARK: - From formulas

/// Collects the steps. What doesn't depend on z or c is calculated right away.
nonisolated private struct Builder {
    enum Operand {
        case constant(Complex)
        case index(Int)
    }

    typealias Step = FractalProgram.Step

    private(set) var steps: [Step] = []
    /// The values without an imaginary part.
    private var realIndices: Set<Int> = []

    private static let i = Operand.constant(Complex(re: 0, im: 1))
    private static let minusI = Operand.constant(Complex(re: 0, im: -1))
    private static let one = real(1)

    private static func real(_ value: Double) -> Operand { .constant(Complex(re: value, im: 0)) }

    mutating func index(of operand: Operand) -> Int {
        switch operand {
        case .index(let index): index
        case .constant(let value): add(.constant(value), isReal: value.im == 0)
        }
    }

    /// Uses the same step again if there is one.
    private mutating func add(_ step: Step, isReal: Bool) -> Int {
        if let index = steps.firstIndex(of: step) { return index + 2 }
        steps.append(step)
        if isReal { realIndices.insert(steps.count + 1) }
        return steps.count + 1
    }

    private func isReal(_ operand: Operand) -> Bool {
        switch operand {
        case .constant(let value): value.im == 0
        case .index(let index): realIndices.contains(index)
        }
    }

    // MARK: Steps

    /// - Parameter isReal: Whether the result has no imaginary part.
    private mutating func apply(
        _ step: (Int) -> Step, to operand: Operand, isReal: Bool = false
    ) -> Operand {
        guard case .constant(let value) = operand else {
            return .index(add(step(index(of: operand)), isReal: isReal))
        }
        return .constant(Self.calculate(step(0), value, value))
    }

    /// - Parameter staysReal: Whether real numbers have a real result. Not so for powers, such as (−4)^½.
    private mutating func apply(
        _ step: (Int, Int) -> Step, to left: Operand, _ right: Operand, staysReal: Bool = true
    ) -> Operand {
        if case .constant(let left) = left, case .constant(let right) = right {
            return .constant(Self.calculate(step(0, 1), left, right))
        }
        let isReal = staysReal && isReal(left) && isReal(right)
        return .index(add(step(index(of: left), index(of: right)), isReal: isReal))
    }

    private static func calculate(_ step: Step, _ left: Complex, _ right: Complex) -> Complex {
        withUnsafeTemporaryAllocation(of: Complex.self, capacity: 2) { values in
            values[0] = left
            values[1] = right
            return step.value(from: values)
        }
    }

    // MARK: Formulas

    mutating func compile(_ syntax: MathSyntax) -> Operand {
        switch syntax {
        case .number(let value, _), .slider(_, let value): return Self.real(value)
        case .constant("i"): return Self.i
        case .constant(let name): return Self.real(MathSyntax.value(ofConstant: name))
        case .variable(let name): return .index(name == "c" ? 1 : 0)
        case .parentheses(let content), .positive(let content): return compile(content)
        case .negative(let operand): return negative(compile(operand))
        case .sum(let left, let right): return apply(Step.add, to: compile(left), compile(right))
        case .difference(let left, let right):
            return apply(Step.subtract, to: compile(left), compile(right))
        case .product(let left, let right, _): return product(compile(left), compile(right))
        case .quotient(let left, let right):
            let left = compile(left), right = compile(right)
            if case .index = left, case .constant(let value) = right, value != .zero {
                return product(left, apply(Step.divide, to: Self.one, right))
            }
            return apply(Step.divide, to: left, right)
        case .power(let base, let exponent): return power(compile(base), compile(exponent))
        case .call(let name, let exponent, let argument):
            let value = call(name, compile(argument))
            return exponent.map { power(value, compile($0)) } ?? value
        // The parser doesn't let them through.
        case .pieces: return Self.real(.nan)
        }
    }

    private mutating func negative(_ operand: Operand) -> Operand {
        apply(Step.negate, to: operand, isReal: isReal(operand))
    }

    private mutating func product(_ left: Operand, _ right: Operand) -> Operand {
        if case .index(let one) = left, case .index(let other) = right, one == other {
            return apply(Step.square, to: left, isReal: isReal(left))
        }
        return apply(Step.multiply, to: left, right)
    }

    private mutating func power(_ base: Operand, _ exponent: Operand) -> Operand {
        if case .constant(let value) = exponent, value.im == 0, abs(value.re) <= 1_048_576,
           value.re == value.re.rounded() {
            let result = power(base, Int(abs(value.re)))
            return value.re < 0 ? apply(Step.divide, to: Self.one, result) : result
        }
        if case .constant(let value) = base, value != .zero {
            let logarithm = value.logarithm
            // e to the power of something.
            if logarithm == Complex(re: 1, im: 0) { return apply(Step.exponential, to: exponent) }
            return apply(Step.exponential, to: product(.constant(logarithm), exponent))
        }
        return apply(Step.power, to: base, exponent, staysReal: false)
    }

    /// By squaring again and again, which takes few steps.
    private mutating func power(_ base: Operand, _ exponent: Int) -> Operand {
        guard exponent > 0 else { return Self.one }
        var result: Operand?, square = base, rest = exponent
        while true {
            if rest & 1 == 1 { result = result.map { product($0, square) } ?? square }
            rest >>= 1
            guard rest > 0 else { return result ?? Self.one }
            square = apply(Step.square, to: square, isReal: isReal(square))
        }
    }

    private mutating func call(_ name: String, _ z: Operand) -> Operand {
        switch name {
        case "conj": return isReal(z) ? z : apply(Step.conjugate, to: z)
        case "re": return isReal(z) ? z : apply(Step.real, to: z, isReal: true)
        case "im": return apply(Step.imaginary, to: z, isReal: true)
        case "abs":
            return apply(isReal(z) ? Step.absoluteReal : Step.absolute, to: z, isReal: true)
        case "sqrt": return apply(Step.squareRoot, to: z)
        case "cbrt": return apply(Step.power, to: z, Self.real(1.0 / 3), staysReal: false)
        case "exp": return apply(Step.exponential, to: z)
        case "ln": return apply(Step.logarithm, to: z)
        case "log", "log10": return logarithm(z, base: 10)
        case "log2": return logarithm(z, base: 2)
        case "sin": return apply(Step.sine, to: z)
        case "cos": return apply(Step.cosine, to: z)
        case "tan": return apply(Step.tangent, to: z)
        case "sec": return apply(Step.divide, to: Self.one, call("cos", z))
        case "csc": return apply(Step.divide, to: Self.one, call("sin", z))
        case "cot": return apply(Step.divide, to: Self.one, call("tan", z))
        case "sinh": return product(Self.minusI, call("sin", product(Self.i, z)))
        case "cosh": return call("cos", product(Self.i, z))
        case "tanh": return product(Self.minusI, call("tan", product(Self.i, z)))
        case "asin", "arcsin":
            // −i ln(iz + √(1 − z²))
            let root = call("sqrt", apply(Step.subtract, to: Self.one, power(z, 2)))
            let sum = apply(Step.add, to: product(Self.i, z), root)
            return product(Self.minusI, call("ln", sum))
        case "acos", "arccos":
            return apply(Step.subtract, to: Self.real(.pi / 2), call("asin", z))
        case "atan", "arctan":
            // i/2 (ln(1 − iz) − ln(1 + iz))
            let turned = product(Self.i, z)
            let difference = apply(
                Step.subtract, to: call("ln", apply(Step.subtract, to: Self.one, turned)),
                call("ln", apply(Step.add, to: Self.one, turned))
            )
            return product(.constant(Complex(re: 0, im: 0.5)), difference)
        case "asec", "arcsec": return call("acos", apply(Step.divide, to: Self.one, z))
        case "acsc", "arccsc": return call("asin", apply(Step.divide, to: Self.one, z))
        case "acot", "arccot": return call("atan", apply(Step.divide, to: Self.one, z))
        // The parser only knows these names.
        default: return Self.real(.nan)
        }
    }

    private mutating func logarithm(_ z: Operand, base: Double) -> Operand {
        product(call("ln", z), Self.real(1 / log(base)))
    }
}
