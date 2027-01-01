import Foundation
import simd
import Testing
@testable import PlumaPlot

/// What rows of the 3D graph mean.
struct SpaceStatementTests {
    private let wrongKind = MathExpression.ParseError(message: "This is another kind of statement")

    private func function(_ text: String) throws -> SpaceFunction { try content(of: spaceStatement(text)) }

    private func error(_ text: String) -> String? {
        do {
            _ = try MathStatement(parsing: text, for: .three)
            return nil
        } catch {
            return error.message
        }
    }

    // MARK: Functions

    @Test(arguments: [
        ("x^2 + y^2", SpaceAxis.z, SpacePoint(1, 2, 0), 5.0),
        ("z = x - y", .z, SpacePoint(1, 2, 0), -1), ("f(x, y) = x - y", .z, SpacePoint(1, 2, 0), -1),
        ("f(y, x) = x - y", .z, SpacePoint(1, 2, 0), -1), ("f(a, b) = a - b", .z, SpacePoint(1, 2, 0), -1),
        ("f(b, a) = a - b", .z, SpacePoint(1, 2, 0), 1), ("z(x) = x^2", .z, SpacePoint(3, 0, 0), 9),
        ("y = x^2 + z", .y, SpacePoint(2, 0, 1), 5), ("x = y z", .x, SpacePoint(0, 2, 3), 6),
        ("f(x, z) = x - z", .y, SpacePoint(1, 0, 3), -2), ("f(z) = z^2", .x, SpacePoint(0, 0, 3), 9),
        ("f(y, z) = y - z", .x, SpacePoint(0, 1, 3), -2), ("f(z, t) = z - t", .x, SpacePoint(0, 1, 3), 2),
        ("z = 5", .z, SpacePoint(1, 2, 0), 5), ("speed = 3x", .z, SpacePoint(2, 0, 0), 6),
        ("z = r^2", .z, SpacePoint(3, 4, 0), 25), ("z = theta", .z, SpacePoint(0, -1, 0), 1.5 * .pi),
        ("z = r cos(θ)", .z, SpacePoint(3, 4, 0), 3), ("xy", .z, SpacePoint(3, 4, 0), 12),
        ("X + Y", .z, SpacePoint(3, 4, 0), 7),
    ])
    func functionsHaveTheirAxis(
        text: String, output: SpaceAxis, place: SpacePoint, value: Double
    ) throws {
        let function = try function(text)
        #expect(function.output == output)
        #expect(abs(function.compiled()(place) - value) < 1e-12)
    }

    @Test func reciprocalFunctionsHaveInverses() throws {
        #expect(abs(try function("asec x").compiled()(SpacePoint(2, 0, 0)) - .pi / 3) < 1e-12)
        #expect(abs(try function("arccot(x)").compiled()(SpacePoint(1, 0, 0)) - .pi / 4) < 1e-12)
        let ring = try function("acsc((x*4)^2+(y*4)^2)").compiled()
        #expect(abs(ring(SpacePoint(0.25, 0.25, 0)) - .pi / 6) < 1e-12)
        // It is only defined outside of a circle.
        #expect(ring(.zero).isNaN)
    }

    @Test func conditionsLimitFunctions() throws {
        let value = try function("x y for 0 < x < 1 and y > 0").compiled()
        #expect(value(SpacePoint(0.5, 4, 0)) == 2)
        #expect(value(SpacePoint(0.5, -4, 0)).isNaN)
        #expect(value(SpacePoint(2, 4, 0)).isNaN)
        let pieces = try function("1 for x < 0, 2 for y < 0, 3 otherwise").compiled()
        #expect([SpacePoint(-1, 1, 0), SpacePoint(1, -1, 0), SpacePoint(1, 1, 0)].map(pieces) == [1, 2, 3])
    }

    /// The 2D graph has no use for it.
    @Test func andIsOnlyForSpace() {
        #expect(throws: MathExpression.ParseError.self) {
            try MathStatement(parsing: "x for x > 0 and x < 1")
        }
    }

    @Test func cylindricalSurfacesGoAroundOnce() throws {
        for (text, end) in [
            ("r = 2", 2 * Double.pi), ("r = z", 2 * .pi), ("r = 2cos(θ)", .pi), ("r = 2 + cos(3θ)", 2 * .pi),
            ("r(θ) = sin(θ/2)", 4 * .pi), ("r = 1 for 0 < θ < 1", 1), ("r = θ", 40 * .pi),
        ] {
            let function: CylindricalFunction = try content(of: spaceStatement(text))
            #expect(function.angles.lowerBound == 0)
            #expect(abs(function.angles.upperBound - end) < 1e-9, "\(text)")
        }
        let cone: CylindricalFunction = try content(of: spaceStatement("r = z"))
        let point = CylindricalFunction.point(angle: .pi / 2, height: 3, cone.compiled())
        #expect(abs(point.x) < 1e-12 && point.y == 3 && point.z == 3)
    }

    @Test func sphericalSurfacesGoAroundOnce() throws {
        let half = Double.pi / 2
        for (text, turns, elevations) in [
            ("ρ = 2", 1.0, -half...half), ("rho = 2 + cos(3phi)", 1, -half...half),
            ("ρ(θ, φ) = 2 + sin(θ)cos(φ)", 1, -half...half), ("ρ(φ) = sin(φ)", 1, -half...half),
            // The opposite place isn't the same one, unlike for cylindrical ones.
            ("ρ = cos(θ)", 1, -half...half), ("ρ = 2 + sin(θ/2)", 2, -half...half), ("ρ = θ", 20, -half...half),
            ("ρ = θ φ for 0 <= θ <= pi and φ > 0", 0.5, 0...half), ("ρ = 1 for 0 < φ < 1", 1, 0...1),
        ] {
            let function: SphericalFunction = try content(of: spaceStatement(text))
            #expect(function.angles.lowerBound == 0)
            #expect(abs(function.angles.upperBound - turns * 2 * .pi) < 1e-9, "\(text)")
            #expect(function.elevations == elevations, "\(text)")
        }
    }

    /// The second angle goes up from the plane of x and y.
    @Test func sphericalPlaces() throws {
        let sphere: SphericalFunction = try content(of: spaceStatement("ρ = 2")), half = Double.pi / 2
        let places: [(angle: Double, elevation: Double, place: SpacePoint)] = [
            (0, 0, SpacePoint(2, 0, 0)), (half, 0, SpacePoint(0, 2, 0)), (1, half, SpacePoint(0, 0, 2)),
            (1, -half, SpacePoint(0, 0, -2)), (0, half / 3, SpacePoint(sqrt(3), 0, 1)),
        ]
        for (angle, elevation, place) in places {
            let point = SphericalFunction.point(angle: angle, elevation: elevation, sphere.compiled())
            #expect(distance(point, place) < 1e-12)
            #expect(abs(point.elevation - elevation) < 1e-12)
        }
    }

    @Test func sphericalCoordinatesInOtherRows() throws {
        let inequality: SpaceInequality = try content(of: spaceStatement("rho < 3"))
        #expect(inequality.compiled()(SpacePoint(1, 2, 1)) && !inequality.compiled()(SpacePoint(2, 2, 2)))
        let sphere: SpaceSurface = try content(of: spaceStatement("(cos φ cos θ, cos φ sin θ, sin φ)"))
        #expect(sphere.inputNames == ["θ", "φ"])
    }

    /// Only names that are math are read.
    @Test func lettersAreTypedAsWords() throws {
        for (text, same) in [
            ("rho = 2 + sin phi", "ρ = 2 + sin φ"), ("Rho = sinphi", "ρ = sinφ"), ("ϱ = ϕ", "ρ = φ"),
            ("rho(theta, phi) = theta phi", "ρ(θ, φ) = θ φ"),
        ] {
            #expect(try spaceStatement(text) == spaceStatement(same), "\(text)")
        }
        for name in ["rhombus", "graphic", "sphinx"] {
            #expect(try function("\(name) = x + y").formula.name == name)
        }
        #expect(throws: MathExpression.ParseError.self) { try MathStatement(parsing: "phi") }
    }

    // MARK: Curves, surfaces and points

    @Test func curvesHaveOneVariable() throws {
        let helix: SpaceCurve = try content(of: spaceStatement("(cos(t), sin(t), t/5)"))
        #expect(helix.inputs == -100...100)
        #expect(helix.compiled()(0) == SpacePoint(1, 0, 0))
        let circle: SpaceCurve = try content(of: spaceStatement("c(s) = (cos(s), sin(s), 2)"))
        #expect(circle.inputs == 0...2 * .pi)
        #expect(circle.inputName == "s")
        let line: SpaceCurve = try content(of: spaceStatement("(t, t, t) for 0 <= t < 2"))
        #expect(line.inputs == 0...2)
        #expect(line.ends == [
            SpaceCurveEnd(point: .zero, isIncluded: true),
            SpaceCurveEnd(point: SpacePoint(2, 2, 2), isIncluded: false),
        ])
        let closed: SpaceCurve = try content(of: spaceStatement("(cos(t), sin(t), 0) for 0 <= t <= 2pi"))
        #expect(closed.ends.isEmpty)
    }

    @Test func surfacesHaveTwoVariables() throws {
        let helicoid: SpaceSurface = try content(of: spaceStatement("(u cos(v), u sin(v), v)"))
        #expect(helicoid.inputNames == ["u", "v"])
        #expect(helicoid.firstInputs == -10...10)
        #expect(helicoid.secondInputs == -10...10)
        #expect(helicoid.compiled()(2, 0) == SpacePoint(2, 0, 0))
        let torus: SpaceSurface = try content(of: spaceStatement(
            "((3 + cos(v)) cos(u), (3 + cos(v)) sin(u), sin(v))"
        ))
        #expect(torus.firstInputs == 0...2 * .pi)
        #expect(torus.secondInputs == 0...2 * .pi)
        for separator in ["and", ","] {
            let text = "(u, v, u v) for 0 < u < 1 \(separator) v > 2"
            let part: SpaceSurface = try content(of: spaceStatement(text))
            #expect(part.firstInputs == 0...1)
            #expect(part.secondInputs == 2...12)
            #expect(part.compiled()(0.5, 1).x.isNaN)
        }
        let named: SpaceSurface = try content(of: spaceStatement("s(b, a) = (a, b, 0)"))
        #expect(named.compiled()(1, 2) == SpacePoint(2, 1, 0))
    }

    @Test func pointsHaveThreeCoordinates() throws {
        let list: SpacePointList = try content(of: spaceStatement("(1, 2, 3), (pi, 1/2, -1)"))
        #expect(list.points == [SpacePoint(1, 2, 3), SpacePoint(.pi, 0.5, -1)])
        #expect(error("(1, 2)") == "Points have three coordinates, like (1, 2, 3)")
        #expect(error("(1, 2, 1/0)") == "A coordinate is undefined")
    }

    // MARK: Equations and inequalities

    @Test(arguments: [
        ("x^2 + y^2 + z^2 = 9", SpacePoint(0, 0, 3)), ("x^2 = 9", SpacePoint(-3, 1, 2)),
        ("z = x + z", SpacePoint(0, 1, 2)), ("y = x y", SpacePoint(1, 5, 5)), ("r = x", SpacePoint(2, 0, 7)),
        ("θ = pi/2", SpacePoint(0, 2, 1)), ("sin(x) = 0", SpacePoint(0, 1, 2)), ("xyz = 1", SpacePoint(1, 2, 0.5)),
        ("(x - y)^2 = 0", SpacePoint(2, 2, 1)), ("y = r", SpacePoint(0, 3, 1)),
        ("φ = pi/4", SpacePoint(3, 4, 5)), ("z = ρ/2", SpacePoint(3, 0, 3.0.squareRoot())),
        ("ρ = 2 + z", SpacePoint(2, 0, 0)), ("ρ = r", SpacePoint(3, 4, 0)),
    ])
    func equationsAreTrueAtPoints(text: String, place: SpacePoint) throws {
        let equation: SpaceEquation = try content(of: spaceStatement(text))
        #expect(abs(equation.compiled()(place)) < 1e-12)
        #expect(abs(equation.compiled()(place + SpacePoint(0.1, 0.2, 0.3))) > 1e-3)
    }

    @Test func inequalitiesAreTrueOnOneSide() throws {
        for (text, isStrict, isTrueOnEdge) in [
            ("z > x^2 + y^2", true, false), ("z >= x^2 + y^2", false, true), ("x^2 + y^2 ≤ z", false, true),
        ] {
            let inequality: SpaceInequality = try content(of: spaceStatement(text))
            let isTrue = inequality.compiled()
            #expect(inequality.sign.isStrict == isStrict)
            #expect(isTrue(SpacePoint(0, 0, 1)))
            #expect(!isTrue(SpacePoint(2, 0, 1)))
            #expect(isTrue(SpacePoint(1, 0, 1)) == isTrueOnEdge)
        }
    }

    @Test(arguments: [
        ("x + z", "Write an equation, like z = x + y"), ("a x", "Use x and y, not a"),
        ("x^2 = a", "Use only x, y and z, not a"), ("1 = 1", "An equation needs a variable, like x"),
        ("f(x, y) = q", "Unknown variable “q”"), ("f(x, x) = x", "Use two different variables"),
        ("(a cos(t), t, 1)", "Use t for a curve, or u and v for a surface"),
        ("x^2 = 9 for x > 0", "Only functions can have conditions"),
        ("0 < x < 3", "Use only one inequality sign"), ("e(x) = x", "“e” already has a meaning"),
        ("x^2 +", "This function is incomplete"), ("2cos(φ)", "Write an equation, like z = x + y"),
        ("f(θ, φ) = θ", "Write an equation, like z = x + y"), ("ρ(x, y) = x", "Write ρ with θ and φ, like ρ = 2 + cos(φ)"),
        ("ρ(θ) = φ", "Unknown variable “φ”"), ("ρ = 2 + q", "Use only x, y and z, not q"),
    ])
    func mistakesAreExplained(text: String, message: String) {
        #expect(error(text) == message)
    }

    // MARK: Rows

    @Test(arguments: [
        ("a x^2 + b y^2", ["a", "b"]), ("(a cos(t), a sin(t), t)", ["a"]), ("(u, v, a u)", ["a"]),
        ("(a, b, c)", ["a", "b", "c"]), ("x^2 + y^2 + z^2 = a", ["a"]), ("z > k x", ["k"]),
        ("f(x, y) = m x", ["m"]), ("sn(x)", []), ("g(x) + 1", []), ("a + b", []),
        ("rho = a cos(phi)", ["a"]), ("ρ(φ) = a φ", ["a"]),
    ])
    func missingSlidersAreFound(text: String, names: [String]) {
        #expect(PlottedFunction(text, dimensions: .three).missingSliders == names)
    }

    @Test func slidersChangeRows() throws {
        var rows = functions("a x", "a = 3", dimensions: .three)
        rows.updateSliderValues()
        guard case .space(.function(let function)) = rows[0].statement else { throw wrongKind }
        #expect(function.compiled()(SpacePoint(2, 0, 0)) == 6)
        #expect(rows[1].kind == "Slider")
        // A coordinate can't have one.
        #expect(PlottedFunction("z = 3", dimensions: .three).slider == nil)
        #expect(PlottedFunction("t = 3", dimensions: .three).slider != nil)
        let added = functions("b y", dimensions: .three)
        guard case .insert(let sliders, at: 1) = added.addingMissingSliders(for: added[0].id) else {
            Issue.record("No slider")
            return
        }
        #expect(sliders.map(\.dimensions) == [.three])
    }

    @Test func strictInequalitiesHaveNoSolidLines() {
        let rows = functions("z > x", "z ≥ x", "(1, 2, 3)", dimensions: .three)
        #expect(rows.map(\.lineStyles) == [[.dashed, .dotted], LineStyle.allCases, []])
    }

    @Test func tablesHaveAThirdColumnAndAPlane() throws {
        var row = PlottedFunction.nextTable(after: [], for: .three)
        let first = try #require(row.table?.rows.first)
        row.table?.setText("x\ty\tz\n0\t0\t1\n1\t0\t3\n0\t1\t0\n2\t2\t3", of: first.x.id)
        #expect(row.spacePoints == [
            SpacePoint(0, 0, 1), SpacePoint(1, 0, 3), SpacePoint(0, 1, 0), SpacePoint(2, 2, 3),
        ])
        row.table?.showsBestFit = true
        #expect(row.title == "z = 2x - y + 1")
        #expect(row.fitTexts?.rSquared == "R² = 1")
        guard case .space(.function(let plane)) = row.statement else { throw wrongKind }
        #expect(abs(plane.compiled()(SpacePoint(5, 1, 0)) - 10) < 1e-12)

        row.table = DataTable(dimensions: .three)
        let cell = try #require(row.table?.rows.first)
        row.table?.setText("0\t0\t1\n1\t1\t3\n2\t2\t0", of: cell.x.id)
        row.table?.showsBestFit = true
        #expect(row.errorMessage == "A plane needs three points that aren’t on a line")
    }

    @Test func formulasAreTypeset() throws {
        for text in [
            "x^2 + y^2", "r = 2 + cos(3θ)", "ρ = 2 + cos(3φ)", "(cos(t), sin(t), t)", "(1, 2, 3)", "x^2 + z^2 = 1", "z > 1",
            "(u, v, 1) for 0 < u < 1 and 0 < v < 1", "1 for x < 0, 2 otherwise",
        ] {
            let statement = try MathStatement(parsing: text, for: .three)
            #expect(MathTypesetter.box(for: statement, fontSize: 18).width > 10)
        }
        #expect(try MathStatement(parsing: "1 for x < 0, 2 otherwise", for: .three).hasSeveralPieces)
    }

    /// Typing them the way they look leads to the same text.
    @Test(arguments: [
        "x^2/2 + y", "xyz = 1", "(u, v, uv) for 0 < u < 1 and v > 0", "xz + yz = sin(xy)", "ρ = 2 - sin(φ)/3",
        "rho(theta, phi) = theta phi",
    ])
    func naturalInputKeepsTheMeaning(text: String) throws {
        let read = MathRow(reading: text, in: .space).text(in: .space)
        let statement = try MathStatement(parsing: text, for: .three)
        #expect(try MathStatement(parsing: read, for: .three).isSame(as: statement))
    }
}

private extension MathStatement {
    func isSame(as other: MathStatement) -> Bool {
        guard case .space(let first) = self, case .space(let second) = other else { return false }
        return first == second
    }
}

@MainActor struct SurfaceStyleTests {
    @Test(arguments: [
        ("x + y", true), ("r = 2", true), ("ρ = 2", true), ("(u, v, uv)", true), ("x^2 + y^2 + z^2 = 4", true), ("z < 1", true),
        ("(t, t, t)", false), ("(1, 2, 3)", false), ("", false),
    ])
    func onlySurfacesHaveAGrid(text: String, isSurface: Bool) {
        #expect(PlottedFunction(text, dimensions: .three).isSurface == isSurface)
        #expect(!PlottedFunction("x^2").isSurface)
    }
}
