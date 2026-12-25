import CoreGraphics
import Testing
@testable import PlumaPlot

struct MathTypesetterTests {
    /// Without the left side.
    func box(_ text: String) throws -> MathBox {
        MathTypesetter.box(for: try MathExpression(parsing: text).formula.body, fontSize: 100)
    }

    @Test(arguments: [
        ("(x+1)/(x-1)", "((x+1))/((x-1))"),
        ("x^2", "x^(2)"),
        ("sqrt(x)", "sqrt x"),
        ("abs(x)", "abs x"),
    ])
    func groupingParenthesesVanish(text: String, equivalent: String) throws {
        #expect(try box(text) == box(equivalent))
    }

    @Test(arguments: [("(x)", "x"), ("(x+1)^2", "x+1^2"), ("sin(x)", "sin x"), ("2(x)", "2x")])
    func otherParenthesesStay(text: String, without: String) throws {
        #expect(try box(text).width > box(without).width + 20)
    }

    @Test func fractionsStack() throws {
        let fraction = try box("x/2"), row = try box("x*2")
        #expect(fraction.width < row.width)
        #expect(fraction.ascent > row.ascent + 20)
        #expect(fraction.descent > row.descent + 20)
    }

    @Test func powersRiseAndShrink() throws {
        let base = try box("x"), power = try box("x^2"), nested = try box("x^2^2")
        #expect(power.ascent > base.ascent + 20)
        #expect(power.descent == base.descent)
        #expect(nested.width - power.width < power.width - base.width)
    }

    /// The ink of the delimiters must reach past the top and bottom of a tall fraction.
    @Test(arguments: ["(x/2)", "abs(x/2)", "floor(x/2)", "ceil(x/2)", "sqrt(x/2)"])
    func delimitersCoverTallContents(text: String) throws {
        let fraction = try box("x/2"), delimited = try box(text)
        #expect(delimited.ascent > fraction.ascent * 0.95)
        #expect(delimited.descent > fraction.descent * 0.95)
        #expect(delimited.width > fraction.width)
    }

    /// Nothing may be drawn outside the box, or it would be cut off or overlap its neighbor.
    @Test(arguments: [
        "f(t) = t", "y = sqrt(x^2+1)/2", "2^(x/3)", "log2(x)", "log2^3(x)", "cbrt(x/2)",
        "((x/2)/3)/4", "abs(x)^2", "sqrt^2(x)", "1/sqrt(x)", "e^(-x^2/2)", "f",
    ])
    func inkStaysInBox(text: String) throws {
        let box = MathTypesetter.box(for: try MathExpression(parsing: text).formula, fontSize: 100)
        let ink = box.path.boundingBoxOfPath
        #expect(!ink.isEmpty)
        // Italics may lean slightly to the left of their origin.
        #expect(ink.minX > -15 && ink.maxX < box.width + 1)
        #expect(ink.maxY < box.ascent + 1 && ink.minY > -box.descent - 1)
    }

    @Test func equationsShowBothSides() throws {
        func box(_ text: String) throws -> MathBox {
            MathTypesetter.box(for: try MathStatement(parsing: text), fontSize: 100)
        }
        let equation = try box("x^2/2 = 9")
        #expect(equation.width > (try self.box("x^2/2")).width + (try self.box("9")).width)
        #expect(equation.ascent == (try self.box("x^2/2")).ascent)
        #expect(try box("y = x^2") == MathTypesetter.box(
            for: MathExpression(parsing: "y = x^2").formula, fontSize: 100
        ))
    }

    @Test(arguments: ["(", "1/(", "x^(", "sqrt(", "1+1/("])
    func survivesDeepNesting(opening: String) throws {
        let depth = (MathExpression.maximumLength - 1) / (opening.count + 1)
        let text = String(repeating: opening, count: depth) + "x" + String(repeating: ")", count: depth)
        let box = try box(text)
        #expect(box.width.isFinite && box.ascent.isFinite && box.descent.isFinite)
    }
}
