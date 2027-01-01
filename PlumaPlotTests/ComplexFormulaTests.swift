import CoreGraphics
import Testing
@testable import PlumaPlot

/// Formulas in z and c, for fractals.
struct ComplexFormulaTests {
    private let z = MathSyntax.variable("z"), c = MathSyntax.variable("c")
    private let i = MathSyntax.constant("i")

    private func parse(_ text: String) throws -> MathSyntax { try MathSyntax(parsingComplex: text) }

    @Test(arguments: [
        "z^2 + c", "cz(1-z)", "(abs(re(z)) - i abs(im(z)))^2 + c", "conj(z)²+c", "e^(iz)", "Z^2+C",
        "2pi i z", "c sin z", "√z + ∛c", "log2(z) - log10(c)", "arctan(z)/tau", "z³ × c ÷ 2",
    ])
    func isRead(text: String) throws {
        _ = try parse(text)
    }

    @Test func keepsHowItWasWritten() throws {
        #expect(try parse("z^2 + c") == .sum(.power(z, .number(2, text: "2")), c))
        #expect(try parse("cz") == .product(c, z, isExplicit: false))
        #expect(try parse("iz") == .product(i, z, isExplicit: false))
        #expect(try parse("Z + C") == .sum(z, c))
        #expect(try parse("I Z") == .product(i, z, isExplicit: false))
        #expect(try parse("E^z") == parse("e^z"))
        #expect(try parse("re z") == .call("re", power: nil, argument: z))
        #expect(try parse("im(z)") == .call("im", power: nil, argument: .parentheses(z)))
    }

    private static let incomplete = "This function is incomplete"
    private static let noConditions = "Formulas for fractals can’t have conditions"

    @Test(arguments: [
        ("z^2 + x", "Use z and c, not “x”"),
        ("a z", "Use z and c, not “a”"),
        ("floor(z) + c", "Unknown name “floor”"),
        ("z = z^2 + c", "Write only what z becomes, like z^2 + c"),
        ("z^2 for z < 3", noConditions),
        ("z < c", noConditions),
        ("{z}", noConditions),
        ("z^", incomplete),
        ("", incomplete),
        (String(repeating: "z", count: 501), "This function is too long"),
    ])
    func explainsWhatIsWrong(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) { try parse(text) }
    }

    /// As deep as the longest text allows.
    @Test func nestingIsFine() throws {
        _ = try parse(String(repeating: "(", count: 249) + "z" + String(repeating: ")", count: 249))
        _ = try parse(String(repeating: "z^", count: 249) + "z")
    }

    /// Only fractals know these names.
    @Test(arguments: ["conj(x)", "re(x)", "im(x)"])
    func functionListIsUnaffected(text: String) {
        #expect(throws: MathExpression.ParseError.self) { try MathExpression(parsing: text) }
    }

    @Test func iIsALetterInTheFunctionList() throws {
        #expect(try MathExpression(parsing: "i^2").value(at: 3) == 9)
        #expect(throws: MathExpression.ParseError.self) { try MathExpression(parsing: "i x") }
        #expect(try MathExpression(parsing: "E^2").value(at: 3) == 9)
    }

    // MARK: Typesetting

    private func box(_ text: String) throws -> MathBox {
        MathTypesetter.box(for: try parse(text), fontSize: 100)
    }

    @Test func conjugateHasABar() throws {
        let plain = try box("z"), conjugate = try box("conj(z)")
        #expect(conjugate.ascent > plain.ascent + 5)
        #expect(conjugate.width <= plain.width + 20)
        #expect(conjugate == (try box("conj z")))
        #expect(try box("conj(z)^2").ascent > conjugate.ascent)
        let ink = conjugate.path.boundingBoxOfPath
        #expect(ink.maxY <= conjugate.ascent + 1 && ink.maxX <= conjugate.width + 1)
    }

    @Test func partsHaveCapitals() throws {
        #expect(try box("re z").path != box("im z").path)
        // As high as a capital letter.
        #expect(try box("re z").ascent > box("z").ascent + 15)
    }
}
