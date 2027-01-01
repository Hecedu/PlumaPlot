import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct FractalFormulaTests {
    private let size = CGSize(width: 800, height: 600)

    private func isInside(_ id: FractalFormula.ID, _ re: Double, _ im: Double) throws -> Bool {
        let formula = try #require(FractalFormula.famous.first { $0.id == id })
        return FractalSet(rule: formula.rule).escapeTime(x: re, y: im, steps: 1000) == nil
    }

    // MARK: Famous ones

    @Test func famousOnesAreInOrder() {
        #expect(FractalFormula.famous.map(\.name)
            == ["Mandelbrot", "Cubic", "Quartic", "Burning Ship", "Tricorn", "Newton"])
        #expect(FractalFormula.famous.map(\.setName)
            == ["Mandelbrot Set", "Cubic", "Quartic", "Burning Ship", "Tricorn", "Newton"])
        #expect(FractalFormula.famous[0].rule == .classic)
        #expect(FractalFormula.famous.dropFirst().allSatisfy { $0.rule.program?.isBasic == true })
    }

    @Test func namesFitInSentences() {
        #expect(FractalFormula.famous.map(\.nameInSentences) == [
            "Mandelbrot set", "Cubic set", "Quartic set", "Burning Ship set", "Tricorn set",
            "Newton set",
        ])
    }

    /// With space around them.
    @Test(arguments: FractalFormula.famous) func setsFitInTheirBounds(formula: FractalFormula) {
        let set = FractalSet(rule: formula.rule), bounds = formula.rule.bounds
        // That of Newton's method is where it finds nothing, which is not in the middle.
        #expect(set.escapeTime(x: 0, y: 0, steps: 1000) == nil || formula.id == .newton)
        for index in 0..<100 {
            let part = Double(index) / 100
            let x = bounds.minX + part * bounds.width, y = bounds.minY + part * bounds.height
            for (x, y) in [(x, bounds.minY), (x, bounds.maxY), (bounds.minX, y), (bounds.maxX, y)] {
                #expect(set.escapeTime(x: x, y: y, steps: 1000) != nil)
            }
        }
    }

    @Test func setsHaveTheirShape() throws {
        for index in 0..<100 {
            let x = -1.2 + 0.024 * Double(index), y = 0.05 + 0.011 * Double(index % 90)
            let cubic = try isInside(.cubic, x, y)
            #expect(try isInside(.cubic, -x, y) == cubic)
            #expect(try isInside(.cubic, x, -y) == cubic)
            // By a third of a turn.
            let (re, im) = (-x / 2 - y * 0.75.squareRoot(), x * 0.75.squareRoot() - y / 2)
            #expect(try isInside(.quartic, re, im) == isInside(.quartic, x, y))
            #expect(try isInside(.tricorn, re, im) == isInside(.tricorn, x, y))
        }
        // The hull of a small ship, which would be on the other side if it were upside down.
        #expect(try isInside(.burningShip, -1.7633, 0.0113))
        #expect(try !isInside(.burningShip, -1.7633, -0.0113))
    }

    @Test(arguments: FractalFormula.famous) func placesBelongToTheirFormula(formula: FractalFormula) throws {
        // Two full pages of the gallery each.
        #expect(formula.places.count == 12 && formula.juliaPlaces.count == 12)
        #expect(formula.places[0].name == "Whole Set" && formula.places[0].part == nil)
        for places in [formula.places, formula.juliaPlaces] {
            #expect(Set(places.map(\.name)).count == places.count)
            #expect(places.allSatisfy { $0.set.rule == formula.rule })
        }
        #expect(formula.places.allSatisfy { $0.set.c == nil })
        let c = try #require(formula.juliaPlaces[0].set.c)
        #expect(FractalSet(rule: formula.rule).escapeTime(x: c.re, y: c.im, steps: 1000) == nil
            || formula.id == .newton)
        // Both the set and its surroundings can be seen.
        for place in formula.places {
            let times = place.escapeTimes(columns: 40, rows: 30, in: size)
            #expect(times.contains { $0 != nil }, "\(formula.name), \(place.name)")
            #expect(Set(times.compactMap { $0.map(Int.init) }).count > 5, "\(formula.name), \(place.name)")
        }
    }

    // MARK: Choosing

    @Test func startsWithTheMandelbrotSet() {
        let explorer = FractalExplorer()
        #expect(explorer.formula.id == .mandelbrot && explorer.largeSet == .mandelbrot)
    }

    @Test func formulasAreFoundAsTheyWereLeft() {
        var explorer = FractalExplorer()
        explorer.visit(FractalPlace.mandelbrot[1], in: size)
        explorer.dragPoint(to: CGPoint(x: 100, y: 100), in: size)
        explorer.swap()
        let moved = explorer.changeViewport(in: size) { $0.zoom(by: 3) }
        explorer.swap()
        explorer.palette = FractalPalette.all[3]
        explorer.detail = 2
        let c = explorer.c, viewport = explorer.viewport(in: size)

        explorer.choose(.burningShip)
        #expect(explorer.formula.name == "Burning Ship")
        #expect(explorer.viewport(in: size) == explorer.home(in: size))
        #expect(explorer.c == explorer.formula.juliaPlaces[0].set.c)
        #expect(explorer.largeSet == FractalSet(rule: explorer.formula.rule))
        #expect(explorer.smallSet == .julia(explorer.formula.rule, c: explorer.c))
        #expect(explorer.palette == FractalPalette.all[3] && explorer.detail == 2)
        explorer.dragPoint(to: CGPoint(x: 400, y: 300), in: size)
        explorer.visit(explorer.formula.places[1], in: size)

        explorer.choose(.mandelbrot)
        #expect(explorer.c == c && explorer.viewport(in: size) == viewport)
        #expect(explorer.isShowing(FractalPlace.mandelbrot[1], in: size))
        explorer.swap()
        #expect(explorer.viewport(in: size) == moved)
        // Its picture is of the set of all c, so that is what it shows.
        explorer.choose(.burningShip)
        #expect(!explorer.isJuliaLarge)
        #expect(explorer.isShowing(explorer.formula.places[1], in: size))
    }

    /// Where it was left, and with the same point.
    @Test func choosingTheSameFormulaShowsItsSet() {
        var explorer = FractalExplorer()
        explorer.visit(FractalPlace.mandelbrot[1], in: size)
        explorer.visit(FractalPlace.julia[1], in: size)
        let c = explorer.c
        explorer.choose(.mandelbrot)
        #expect(!explorer.isJuliaLarge && explorer.c == c)
        #expect(explorer.isShowing(FractalPlace.mandelbrot[1], in: size))
    }

    @Test func choosingIsAJump() {
        var explorer = FractalExplorer()
        explorer.zoom(by: 2, around: .zero, in: size, glides: true)
        explorer.choose(.cubic)
        #expect(explorer.jumpCount == 1 && !explorer.isGliding)
        explorer.choose(.cubic)
        #expect(explorer.jumpCount == 1)
    }

    @Test func onlyThePointOfTheFormulaMoves() {
        var explorer = FractalExplorer()
        let c = explorer.c
        explorer.dragPoint(to: CGPoint(x: 100, y: 100), in: size)
        let placed = explorer.c
        #expect(placed != c)
        explorer.choose(.tricorn)
        let first = explorer.c
        let isDragged = explorer.dragPoint(to: CGPoint(x: 300, y: 200), in: size)
        #expect(isDragged)
        #expect(explorer.c != first)
        explorer.choose(.mandelbrot)
        #expect(explorer.c == placed)
    }

    /// Where the set of all c is the small one, it has the bounds of the formula.
    @Test func pointCanBeMovedInTheSmallPicture() {
        var explorer = FractalExplorer()
        explorer.choose(.burningShip)
        explorer.swap()
        let small = CGSize(width: 200, height: 150)
        let mark = explorer.smallSet.home(in: small).screenPoint(of: explorer.c, in: small)
        #expect(explorer.isOnPoint(mark, in: small, isSmall: true))
    }

    // MARK: Newton's method

    private func newton() throws -> FractalFormula {
        try #require(FractalFormula.famous.first { $0.id == .newton })
    }

    /// The famous picture is the small Julia set.
    @Test(arguments: FractalFormula.famous) func opensWithTheWholeSet(formula: FractalFormula) {
        var explorer = FractalExplorer()
        explorer.swap()
        explorer.choose(formula.id)
        let whole = FractalSet(rule: formula.rule)
        #expect(!explorer.isJuliaLarge && explorer.largeSet == whole)
        #expect(explorer.viewport(in: size) == whole.home(in: size))
        #expect(explorer.smallSet == .julia(formula.rule, c: formula.firstPoint))
        // Also from its own Julia set.
        explorer.swap()
        explorer.choose(formula.id)
        #expect(explorer.largeSet == whole)
    }

    /// From each of the three, and looking the same when turned by a third.
    @Test func newtonFindsTheCubeRoots() throws {
        let newton = try newton(), set = FractalSet.julia(newton.rule, c: newton.firstPoint)
        #expect(set.c == Complex(re: 1, im: 0))
        for index in 0..<3 {
            let angle = Double(index) * 2 * .pi / 3
            let escape = try #require(set.escape(x: 1.1 * cos(angle), y: 1.1 * sin(angle), steps: 100))
            #expect(abs(escape.turn - Double(index) / 3) < 1e-4 && escape.time < 4)
        }
        for index in 0..<200 {
            let x = 0.03 + 0.007 * Double(index), y = 0.9 - 0.005 * Double(index % 90)
            let (re, im) = (-x / 2 - y * 0.75.squareRoot(), x * 0.75.squareRoot() - y / 2)
            let one = try #require(set.escape(x: x, y: y, steps: 500))
            let other = try #require(set.escape(x: re, y: im, steps: 500))
            #expect(abs(one.time - other.time) < 1e-6)
            let turn = other.turn - one.turn
            #expect(abs(turn - turn.rounded(.down) - 1.0 / 3) < 1e-4)
        }
    }

    /// Some points c have places from which it goes around in circles.
    @Test func newtonCanMissTheRoots() throws {
        let newton = try newton()
        #expect(newton.juliaPlaces[1].name == "Diamonds")
        let set = newton.juliaPlaces[1].set
        #expect(set.escapeTime(x: 0, y: 0, steps: 5000) == nil)
        #expect(FractalSet(rule: newton.rule).escapeTime(x: 0.31, y: 1.63, steps: 5000) == nil)
    }

    // MARK: One's own

    @Test(arguments: [
        ("z^", "This function is incomplete"), ("", "This function is incomplete"),
        ("c^2", "Use z, so that each step goes on from the last"),
        ("z^2 + x", "Use z and c, not “x”"),
    ])
    func unreadableTextIsExplained(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) {
            try FractalFormula.syntax(parsing: text)
        }
    }

    /// With z starting at 0, as it does unless it is changed.
    @Test(arguments: SavedFormulaEditor.examples)
    func suggestedFormulasShowSomething(text: String) throws {
        let formula = try FractalFormula.saved(SavedFormula(
            id: "1", name: "Mine", text: text, start: "0", point: .zero
        ))
        let times = formula.places[0].escapeTimes(in: size)
        #expect(times.contains { $0 == nil })
        #expect(Set(times.compactMap { $0.map(Int.init) }).count > 3)
    }

    @Test func startIsAConstant() throws {
        #expect(try FractalFormula.start(parsing: "1/2") == Complex(re: 0.5, im: 0))
        #expect(try FractalFormula.start(parsing: "i/2") == Complex(re: 0, im: 0.5))
        for text in ["z", "c", "1/0", "", "1+", "x"] {
            #expect(throws: MathExpression.ParseError(message: "Enter a number, like 1/2 or i"), "\(text)") {
                try FractalFormula.start(parsing: text)
            }
        }
    }
}
