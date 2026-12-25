import Foundation
import Testing
@testable import PlumaPlot

struct MathExpressionTests {
    @Test(arguments: [
        ("x", 3.0, 3.0),
        ("1 + 2 * 3", 0, 7),
        ("10 - 4 - 3", 0, 3),
        ("12 / 2 / 3", 0, 2),
        ("(1 + 2) * 3", 0, 9),
        (".5x", 4, 2),
        ("X^2", 3, 9),
        // Powers bind tighter than a leading minus, and group to the right.
        ("-x^2", 3, -9),
        ("2^3^2", 0, 512),
        ("2^-x", 1, 0.5),
        ("x²", 3, 9),
        // Implicit multiplication
        ("2x", 3, 6),
        ("2x^2", 3, 18),
        ("3(x+1)(x-1)", 2, 9),
        ("x(x+1)", 2, 6),
        ("2pi", 0, 2 * Double.pi),
        ("2πx", 1, 2 * Double.pi),
        ("ex", 2, 2 * M_E),
        ("xsin(x)", 1, sin(1.0)),
        // e is always Euler's number
        ("e", 0, M_E),
        ("2e", 0, 2 * M_E),
        ("e^x", 2, pow(M_E, 2)),
        ("xe^x", 2, 2 * pow(M_E, 2)),
        ("xex", 3, 9 * M_E),
        ("e(x+1)", 1, 2 * M_E),
        ("esin(x)", 1, M_E * sin(1.0)),
        ("ln e", 0, 1),
        ("y = e", 0, M_E),
        ("f(t) = te", 2, 2 * M_E),
        // Functions
        ("sin(x)", 1, sin(1.0)),
        ("sin x", 1, sin(1.0)),
        ("sin 2x", 1, sin(2.0)),
        ("sin x^2", 2, sin(4.0)),
        ("sin x cos x", 1, sin(1.0) * cos(1.0)),
        ("sin x + 1", 1, sin(1.0) + 1),
        ("sin(x)^2", 1, sin(1.0) * sin(1.0)),
        ("sin^2(x)", 1, sin(1.0) * sin(1.0)),
        ("sqrt(x)", 9, 3),
        ("cbrt(x)", -8, -2),
        ("abs(-x)", 4, 4),
        ("ln(e)", 0, 1),
        ("log(1000)", 0, 3),
        ("log10(1000)", 0, 3),
        ("log2(8)", 0, 3),
        ("log10 x", 1000, 3),
        ("log 20x", 5, 2),
        ("log20x", 5, 2),
        ("exp(x)", 1, M_E),
        // Pasted or habitual notation
        ("y = x + 1", 1, 2),
        ("f(x) = x + 1", 1, 2),
        // Any names, not just x and y
        ("z = t", 4, 4),
        ("t^2", 3, 9),
        ("g(t) = 2t", 3, 6),
        ("speed = 3t", 2, 6),
        ("v1 = 2t", 3, 6),
        ("w = 2πθ", 1, 2 * Double.pi),
        ("T = t + 1", 1, 2),
        ("E = 2t", 3, 6),
        ("z = tsin(t)", 1, sin(1.0)),
        ("z = Sin(t)", 1, sin(1.0)),
        ("y = 5", 1, 5),
        ("6 ÷ 2 × 3 − 1", 0, 8),
        ("√(x)", 9, 3),
        ("√x", 9, 3),
        ("2√x + 1", 9, 7),
        ("x√(x)", 4, 8),
        ("∛(x)", -8, -2),
        ("τ", 0, 2 * Double.pi),
        ("2τx", 1, 4 * Double.pi),
    ] as [(String, Double, Double)])
    func evaluates(text: String, x: Double, expected: Double) throws {
        let expression = try MathExpression(parsing: text)
        #expect(abs(expression.value(at: x) - expected) < 1e-12)
    }

    @Test(arguments: [
        "", "1 +", "* 2", "(x + 1", "x + 1)", "()", "sin", "sin()", "foo(x)",
        "x 2", "2 $ 3", "1.2.3", ".", "x = 2 = 3", "x^", "sin^-1(x)",
        "z =", "= t", "2z = t", "z + 1 = t", "z = z + 1", "x + t", "z = xt", "y = x + y", "y = y^2", "x = x^2", "f(t) = x",
        "e = t", "f(e) = e", "pi = t", "sin(t) = t", "sin = t", "f(2) = t", "τ = t", "√", "√()",
    ])
    func rejects(text: String) {
        #expect(throws: MathExpression.ParseError.self) {
            try MathExpression(parsing: text)
        }
    }

    @Test(arguments: [
        ("z = t", MathExpression.Axis.horizontal),
        ("y = x", .horizontal),
        ("3", .horizontal),
        ("x^2", .horizontal),
        ("y^2", .vertical),
        // With a left side, only x is sideways.
        ("y = 3", .horizontal),
        ("y = x^2", .horizontal),
        ("z = y^2", .horizontal),
        ("t^2", .horizontal),
        ("x = y^2", .vertical),
        ("x = 3", .vertical),
        ("x = t", .vertical),
        ("g(y) = y^2", .vertical),
    ])
    func xStaysHorizontalAndYVertical(text: String, inputAxis: MathExpression.Axis) throws {
        #expect(try MathExpression(parsing: text).inputAxis == inputAxis)
    }

    @Test func undefinedValuesAreNotFinite() throws {
        #expect(!(try MathExpression(parsing: "1/x").value(at: 0).isFinite))
        #expect(!(try MathExpression(parsing: "sqrt(x)").value(at: -1).isFinite))
    }

    /// Text is parsed on every keystroke, so pasted junk must fail rather than exhaust the stack.
    @Test func survivesDeepNestingAndLongInput() throws {
        let depth = MathExpression.maximumLength / 2 - 1
        let nested = String(repeating: "(", count: depth) + "x" + String(repeating: ")", count: depth)
        #expect(try MathExpression(parsing: nested).value(at: 2) == 2)
        #expect(throws: MathExpression.ParseError.self) {
            try MathExpression(parsing: String(repeating: "(", count: 100_000))
        }
    }
}
