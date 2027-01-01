import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct FractalProgramTests {
    /// A formula and its value.
    struct Case: Sendable {
        let text: String, re: Double, im: Double

        init(_ text: String, _ re: Double, _ im: Double) {
            (self.text, self.re, self.im) = (text, re, im)
        }
    }

    private func program(_ text: String) throws -> FractalProgram {
        FractalProgram(try MathSyntax(parsingComplex: text))
    }

    private func expect(
        _ value: Complex, matches example: Case, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(
            hypot(value.re - example.re, value.im - example.im) < 1e-12, "\(example.text) is \(value)",
            sourceLocation: sourceLocation
        )
    }

    // MARK: Values

    static let constants: [Case] = [
        Case("e^(i pi)", -1.0, 0.0),
        Case("i^i", exp(-Double.pi / 2), 0),
        Case("cbrt(-8)", 1, 3.0.squareRoot()),
        Case("conj(3+4i)", 3, -4),
        Case("abs(3+4i)", 5, 0),
        Case("re(3+4i)", 3, 0),
        Case("im(3+4i)", 4, 0),
        Case("sin(i)", 0, sinh(1)),
        Case("cos(i)", cosh(1), 0),
        Case("tan(100i)", 0, 1),
        Case("sinh(i)", 0, sin(1)),
        Case("cosh(i)", cos(1), 0),
        Case("tanh(i)", 0, tan(1)),
        Case("sec(1)", 1 / cos(1), 0),
        Case("csc(1)", 1 / sin(1), 0),
        Case("cot(1)", 1 / tan(1), 0),
        Case("sin(asin(2))", 2, 0),
        Case("cos(acos(2i))", 0, 2),
        Case("tan(atan(2+i))", 2, 1),
        Case("asin(1/2)", .pi / 6, 0),
        Case("acos(1/2)", .pi / 3, 0),
        Case("atan(1)", .pi / 4, 0),
        Case("sec(asec(2+i))", 2, 1),
        Case("csc(acsc(2+i))", 2, 1),
        Case("cot(acot(2+i))", 2, 1),
        Case("sqrt(-4)", 0, 2),
        Case("sqrt(3+4i)", 2, 1),
        Case("sqrt(-3-4i)", 1, -2),
        Case("sqrt(0)", 0, 0),
        Case("ln(-1)", 0, .pi),
        Case("log10(1000)", 3, 0),
        Case("log(100)", 2, 0),
        Case("log2(8)", 3, 0),
        Case("exp(2)", exp(2), 0),
        Case("0^3", 0, 0),
        Case("0^0.5", 0, 0),
        Case("0^0", 1, 0),
        Case("2^-2", 0.25, 0),
        Case("(1+i)/(1-i)", 0, 1),
        Case("-i^2", 1, 0),
        Case("+2i", 0, 2),
        Case("sin^2(1)", pow(sin(1), 2), 0),
        Case("abs^2(1+i)", 2, 0),
        Case("2pi/3 - tau", -4 * .pi / 3, 0),
    ]

    @Test(arguments: constants)
    func constantsHaveTheirValue(_ example: Case) throws {
        let program = try program(example.text)
        expect(program.value(z: Complex(re: 9, im: 9), c: Complex(re: 9, im: 9)), matches: example)
        #expect(program.steps.count == 1, "\(example.text)")
    }

    static let variables: [Case] = [
        Case("z^2 + c", 4.0, 2.0),
        Case("z^3", 2, 11),
        Case("z^4 - z^2z^2", 0, 0),
        Case("1/z", 0.4, -0.2),
        Case("z^-2", 0.12, -0.16),
        Case("conj(z)c", 0, -5),
        Case("abs(z)^2", 5, 0),
        Case("abs(re(-z)) - i abs(im(-z))", 2, -1),
        Case("z/c", 0, 1),
        Case("sqrt(z^2)", 2, 1),
        Case("ln(e^z)", 2, 1),
        Case("e^(ln z)", 2, 1),
        Case("(z^c)/(z^(c-1))", 2, 1),
        Case("sin(z)^2 + cos(z)^2", 1, 0),
        Case("tan(z) - sin(z)/cos(z)", 0, 0),
        Case("-z + c", -1, -3),
        Case("c", 1, -2),
        Case("z", 2, 1),
    ]

    /// The same with variables, which take other paths than what is known in advance. For z = 2 + i and
    /// c = 1 − 2i.
    @Test(arguments: variables)
    func variablesHaveTheirValue(_ example: Case) throws {
        let value = try program(example.text).value(z: Complex(re: 2, im: 1), c: Complex(re: 1, im: -2))
        expect(value, matches: example)
    }

    /// As it is with numbers, however the exponent is written.
    @Test(arguments: ["z^z", "z^0", "z^(z c)", "c^z", "z^re(z)"])
    func anythingToThePowerOfZeroIsOne(text: String) throws {
        expect(try program(text).value(z: .zero, c: .zero), matches: Case(text, 1, 0))
        // 0, 1 − 1, and so on.
        #expect(try FractalSet(formula: "z^z + c").escapeTime(x: -1, y: 0, steps: 100) == nil)
    }

    /// Such as √−4, whose real part, absolute value and conjugate aren't those of a real number.
    @Test(arguments: [
        (Case("abs(re(z)^0.5)", 2, 0), -4.0), (Case("abs(cbrt(re(z)))", 2, 0), -8),
        (Case("re(re(z)^1.5)", 0, 0), -4), (Case("conj(re(z)^0.5)", 0, -2), -4),
    ])
    func powersOfRealNumbersMayBeComplex(example: Case, re: Double) throws {
        let value = try program(example.text).value(z: Complex(re: re, im: 1), c: .zero)
        expect(value, matches: example)
    }

    @Test func largePowersAreShort() throws {
        #expect(try program("z^1000000").steps.count < 50)
        #expect(try program("z^2").steps.count == 1)
    }

    /// Known in advance, so that basic formulas can be drawn further in on the graphics chip.
    @Test(arguments: [
        ("z^2 + c", true), ("z^3 + c", true), ("z^4 + c", true), ("conj(z)^2 + c", true),
        ("(abs(re(z)) - i abs(im(z)))^2 + c", true), ("z^-3 + c", true), ("sqrt(2)z", true),
        ("c z (1 - z)", true), ("sin(1) z + e^2", true), ("sqrt(z)", true), ("sin(z)", false), ("e^z", false),
        ("z^c", false), ("z^0.5", false), ("ln(z)", false),
    ])
    func basicFormulasAreKnown(text: String, isBasic: Bool) throws {
        #expect(try program(text).isBasic == isBasic)
    }

    // MARK: Sets

    @Test func typedClassicIsTheSame() throws {
        let typed = try FractalSet(formula: "z^2 + c")
        var escaped = 0
        for index in 0..<200 {
            let radius = 1.5 * (Double(index) / 200).squareRoot(), angle = 2.4 * Double(index)
            let x = radius * cos(angle), y = radius * sin(angle)
            let expected = FractalSet.mandelbrot.escapeTime(x: x, y: y, steps: 2000)
            let time = typed.escapeTime(x: x, y: y, steps: 2000)
            #expect((time == nil) == (expected == nil), "\(x), \(y)")
            if let time, let expected {
                #expect(abs(time - expected) < 0.005)
                escaped += 1
            }
        }
        #expect(escaped > 50 && escaped < 190)
        for (x, y) in [(-2.0, 0.0), (-1, 0), (0, 0), (0, 1), (0.25, 0)] {
            #expect(typed.escapeTime(x: x, y: y, steps: 2000) == nil)
        }

        let c = Complex(re: -0.8, im: 0.156), julia = try FractalSet(formula: "z^2 + c", c: c)
        for index in 0..<50 {
            let x = -1.5 + 0.06 * Double(index), y = 0.3 - 0.01 * Double(index)
            let expected = FractalSet.julia(c: c).escapeTime(x: x, y: y, steps: 2000)
            let time = julia.escapeTime(x: x, y: y, steps: 2000)
            #expect((time == nil) == (expected == nil))
            #expect(abs((time ?? 0) - (expected ?? 0)) < 0.005)
        }
    }

    @Test func startMatters() throws {
        let logistic = try FractalSet(formula: "c z (1 - z)", start: 0.5)
        for c in [1.0, 3, -1] { #expect(logistic.escapeTime(x: c, y: 0, steps: 2000) == nil) }
        for c in [4.1, -2.1] { #expect(logistic.escapeTime(x: c, y: 0, steps: 2000) != nil) }
        let fromZero = try FractalSet(formula: "c z (1 - z)")
        for c in [4.1, 100, -50] { #expect(fromZero.escapeTime(x: c, y: 0, steps: 2000) == nil) }
    }

    /// However fast the formula grows.
    @Test(arguments: [("z^3 + c", 1.0), ("z^8 + c", 1.3), ("c e^z", 1), ("z^2 + 2z + c", 1)])
    func escapeTimeIsSmooth(text: String, end: Double) throws {
        let set = try FractalSet(formula: text)
        var previous = try #require(set.escapeTime(x: 2, y: 0, steps: 500))
        for x in stride(from: 2.0, through: end, by: -0.0005) {
            let time = try #require(set.escapeTime(x: x, y: 0, steps: 500))
            #expect(abs(time - previous) < 0.1, "\(text) at \(x)")
            previous = time
        }
    }

    /// Dividing by zero, or numbers that are too large.
    @Test(arguments: ["1/z + c", "ln(z) + c", "z^1000000 + c", "0/0 + z", "tan(z)/c", "z^z^z + c"])
    func missingValuesAreNoProblem(text: String) throws {
        let set = try FractalSet(formula: text)
        var points = (0..<100).map { Complex(re: -2 + 0.04 * Double($0), im: 0.3) }
        points += [Complex(re: 1e300, im: 0), Complex(re: -1e300, im: 1e300), .zero]
        for point in points {
            let time = set.escapeTime(x: point.re, y: point.im, steps: 300)
            #expect(time.map { $0.isFinite && $0 >= 0 } ?? true)
        }
    }

    // MARK: Settling

    /// Newton's method for two, three and five roots, with half steps, and other formulas.
    @Test(arguments: [
        ("z - (z^2 - 1)/(2z)", 0.5), ("z - (z^3 - 1)/(3z^2)", 2.0 / 3), ("(2z^3 + c)/(c - 1 + 3z^2)", 2.0 / 3),
        ("z - (z^5 - c)/(5z^4)", 0.8), ("z - (z^3 - 1)/(6z^2)", 5.0 / 6), ("z^2 + c", nil), ("1/z^2 + c", nil),
        ("c z (1 - z)", nil), ("c z", nil), ("z + c", nil), ("sin(z) + c", nil), ("c cos(z)", nil),
        ("abs(z)/2 + c", nil), ("z/2 + e^z", nil), ("conj(z)/2", nil),
    ] as [(String, Double?)])
    func newtonsMethodIsFound(text: String, factor: Double?) throws {
        let found = try program(text).settlingFactor
        #expect((found == nil) == (factor == nil))
        if let found, let factor { #expect(abs(found - factor) < 1e-6) }
    }

    /// Except right at the root, where it takes no time at all.
    @Test func settlingTimeIsSmooth() throws {
        let set = try FractalSet(formula: "z - (z^3 - 1)/(3z^2)", c: .zero)
        var previous = try #require(set.escapeTime(x: 1.1, y: 0, steps: 500))
        for index in 1..<4000 {
            let time = try #require(set.escapeTime(x: 1.1 + 0.001 * Double(index), y: 0, steps: 500))
            #expect(time >= previous - 1e-9 && time - previous < 0.1)
            previous = time
        }
        // The division by 0 is no reason to stay black, or to stop with an error.
        #expect(set.escape(x: 0, y: 0, steps: 500) != nil)
    }
}
