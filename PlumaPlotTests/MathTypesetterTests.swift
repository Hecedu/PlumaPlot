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
        "x for x < 1", "x for x < 1, 2 for x > 1", "x for x < 1, 2 for x > 1, 3",
        "(2, 3)", "A = (1/2, 3), (4, 5)", "c(t) = (cos(t), t^2/2) for 0 < t < 1",
        "a = 2", "a = 1/2 for 0 <= a <= 5",
    ])
    func inkStaysInBox(text: String) throws {
        let box = MathTypesetter.box(for: try MathStatement(parsing: text), fontSize: 100)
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
            for: .function(MathExpression(parsing: "y = x^2")), fontSize: 100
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

/// Math that is being edited.
struct MathRowTypesetterTests {
    private func box(_ text: String) -> MathBox {
        MathTypesetter.box(for: MathRow(reading: text), fontSize: 100)
    }

    /// The row doesn't jump when it is no longer edited.
    @Test(arguments: [
        "x^2/2", "2x + 1", "sin(x)", "sin x", "xsin x", "x*2 - 3", "-x", "sqrt(x+1)/2", "cbrt(x)", "abs(x)^2",
        "log2(x)", "log10 x", "sin^2(x)", "e^(-x^2/2)", "((x/2)/3)/4", "floor(x)ceil(x)", "x sin(x)", "2pi",
        "2^2^x", "1/(1+1/(1+1/x))",
    ])
    func looksLikeTheFinishedFunction(text: String) throws {
        let body = try MathExpression(parsing: text).formula.body
        let finished = MathTypesetter.box(for: body, fontSize: 100), edited = box(text)
        // A typed space after a name may be a little wider than what takes its place.
        #expect(abs(edited.width - finished.width) < 12, "\(edited.width) \(finished.width)")
        #expect(abs(edited.ascent - finished.ascent) < 1 && abs(edited.descent - finished.descent) < 1)
    }

    @Test(arguments: FractalFormula.famous.map(\.text) + ["conj(z/2)", "im(c)+re(z)", "ccos(z)", "2re(z)i"])
    func looksLikeTheFinishedFormula(text: String) throws {
        // Typed spaces may be a little wider than those that take their place.
        let text = text.replacing(" ", with: "")
        let finished = MathTypesetter.box(for: try MathSyntax(parsingComplex: text), fontSize: 100)
        let edited = MathTypesetter.box(for: MathRow(reading: text, in: .complex), fontSize: 100, in: .complex)
        #expect(abs(edited.width - finished.width) < 12, "\(edited.width) \(finished.width)")
        #expect(abs(edited.ascent - finished.ascent) < 1 && abs(edited.descent - finished.descent) < 1)
    }

    /// Every place has a stop, in order, and those of the parts are inside of the whole.
    @Test(arguments: MathRowTests.formulas + ["", "x^", "1/", "x for x < 1/2", "(2, 3^2)", "log10(x)", "asin x", "1/()"])
    func hasAStopForEachPlace(text: String) {
        let editor = MathEditor(MathRow(reading: text)), box = box(text)
        #expect(Set(box.rowLayouts.map(\.path)).count == box.rowLayouts.count)
        for layout in box.rowLayouts {
            let stops = layout.cursorStops
            #expect(stops.count == editor.row(at: layout.path).atoms.count + 1)
            #expect(stops == stops.sorted() && stops.last! <= layout.width + 0.001)
            #expect(layout.frame.minX >= 0 && layout.frame.maxX <= box.width + 0.001)
            #expect(layout.frame.maxY <= box.ascent + 0.001 && layout.frame.minY >= -box.descent - 0.001)
        }
        var place: MathPosition? = MathPosition(), count = 0
        while let current = place {
            #expect(box.rowLayouts.contains { $0.path == current.path })
            count += 1
            place = editor.position(next: current, isForward: true)
        }
        #expect(count == box.rowLayouts.map(\.cursorStops.count).reduce(0, +))
    }

    @Test func emptyPartsTakeSpace() {
        let empty = box("1/"), full = box("1/2")
        #expect(abs(empty.width - full.width) < 1)
        #expect(empty.rowLayouts.contains { $0.isEmpty && $0.path == [.init(atom: 0, part: 1)] })
    }
}
