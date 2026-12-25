import Testing
@testable import PlumaPlot

struct MathSyntaxTests {
    private nonisolated static let x = MathSyntax.variable("x")
    private nonisolated static let two = MathSyntax.number(2, text: "2")
    private nonisolated static let one = MathSyntax.number(1, text: "1")

    @Test(arguments: [
        (".50x", .product(.number(0.5, text: ".50"), x, isExplicit: false)),
        ("2*x", .product(two, x, isExplicit: true)),
        // The x is beside the fraction, not under it.
        ("1/2x", .product(.quotient(one, two), x, isExplicit: false)),
        ("(x+1)/2", .quotient(.parentheses(.sum(x, one)), two)),
        ("-x²", .negative(.power(x, two))),
        ("sin^2(x)", .call("sin", power: two, argument: .parentheses(x))),
        ("sin 2x", .call("sin", power: nil, argument: .product(two, x, isExplicit: false))),
        ("√(x)", .call("sqrt", power: nil, argument: .parentheses(x))),
        ("∛(x)", .call("cbrt", power: nil, argument: .parentheses(x))),
        ("log2(x)", .call("log2", power: nil, argument: .parentheses(x))),
    ] as [(String, MathSyntax)])
    func keepsNotation(text: String, syntax: MathSyntax) throws {
        #expect(try MathExpression(parsing: text).formula.body == syntax)
    }

    @Test func keepsLeftSide() throws {
        let call = try MathExpression(parsing: "f(t) = t").formula
        #expect(call.name == "f" && call.parameter == "t")
        let name = try MathExpression(parsing: "speed = 3t").formula
        #expect(name.name == "speed" && name.parameter == nil)
    }

    @Test(arguments: [
        // Without a left side
        ("x^2", "f", "x"), ("5", "f", "x"), ("e", "f", "x"), ("t^2", "f", "t"), ("y^2", "f", "y"),
        // As written
        ("y = x^2", "y", nil), ("y = 3", "y", nil), ("z = y^2", "z", nil), ("x = y^2", "x", nil),
    ] as [(String, String, String?)])
    func assumesLeftSide(text: String, name: String, parameter: String?) throws {
        let formula = try MathExpression(parsing: text).formula
        #expect(formula.name == name && formula.parameter == parameter)
    }
}
