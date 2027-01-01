//
//  FractalFormula.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// A formula to explore: one of the famous ones, or one of one's own.
nonisolated struct FractalFormula: Identifiable, Sendable {
    enum ID: Hashable {
        case mandelbrot, cubic, quartic, burningShip, tricorn, newton
        case saved(SavedFormula.ID)
    }

    let id: ID
    let name: String
    /// What to call the set of all c.
    var setName: String { id == .mandelbrot ? "Mandelbrot Set" : name }
    var nameInSentences: String { "\(name) set" }

    /// The way it would be typed.
    let text: String
    let syntax: MathSyntax
    let rule: FractalRule
    /// Parts of the set of all c.
    let places: [FractalPlace]
    let juliaPlaces: [FractalPlace]
    /// Where z starts in the set of all c, the way it was typed.
    private(set) var startText = "0"
    /// The point c when it was saved.
    private(set) var savedPoint: Complex?

    /// The first point c, before it is moved.
    var firstPoint: Complex { savedPoint ?? juliaPlaces.first?.set.c ?? .zero }

    /// For one of one's own, what is kept of it.
    var saved: SavedFormula? {
        guard case .saved(let id) = id else { return nil }
        return SavedFormula(id: id, name: name, text: text, start: startText, point: firstPoint)
    }

    static let mandelbrot = FractalFormula(
        id: .mandelbrot, name: "Mandelbrot", text: "z^2 + c", syntax: syntax("z^2 + c"), rule: .classic,
        places: FractalPlace.mandelbrot, juliaPlaces: FractalPlace.julia
    )

    static let famous = [
        mandelbrot,
        famous(
            .cubic, "Cubic", "z^3 + c", CGRect(x: -1.45, y: -1.45, width: 2.9, height: 2.9),
            places: [
                ("Valley", 0.4, 0, 0.12), ("Side Bulb", 0.54, 0.54, 0.3), ("Two Towers", 0, 1.22, 0.35),
                ("Waves", 0.1977, 0.8646, 0.0835), ("Crown", -0.2093, 1.1407, 0.085),
                ("Claw", -0.608, -0.23, 0.09), ("Shoreline", -0.0736, 0.7677, 0.024),
                ("Islet", 0.3365, -0.7448, 0.0146), ("Coral", 0.2404, -1.0981, 0.0031),
                ("Grapes", -0.48834, 0.04578, 0.0028), ("Mini Cubic", -0.12546, -1.12802, 0.0009),
            ],
            juliaPlaces: [
                ("Triple Rabbit", -0.5, 0.5), ("Tripod", 0, 1.05), ("Cauliflower", 0.4, 0),
                ("Pinwheel", 0.53, 0.1), ("Trident", -0.2, 1.08), ("Bear", 0, 0.8),
                ("Nautilus", -0.42, -0.011), ("Elephants", 0.1, -0.791), ("Fir Tree", -0.275, 0.736),
                ("Twigs", -0.635, -0.24), ("Propeller", -0.473, -0.573), ("Boomerangs", -0.51, 0.076),
            ]
        ),
        famous(
            .quartic, "Quartic", "z^4 + c", CGRect(x: -1.45, y: -1.45, width: 2.9, height: 2.9),
            places: [
                ("Valley", 0.5, 0, 0.15), ("Antenna", -1.15, 0, 0.4), ("Mini Quartics", -1.2, 0.02, 0.08),
                ("Lone Island", 0.62, 1.07, 0.08), ("Crab", -0.4836, 0.5026, 0.125),
                ("Trefoil", -1.0517, -0.2152, 0.016), ("Chain", -0.7104, 0.4885, 0.04),
                ("Chandelier", 0.1395, -0.794, 0.237), ("Arrowhead", -0.45917, 0.50296, 0.0013),
                ("Fir Tree", 0.58926, 0.95067, 0.0008), ("Whirlpool", -0.23645, -0.53159, 0.001),
            ],
            juliaPlaces: [
                ("Kite", -1, 0.1), ("Windmill", -0.7, 0.45), ("Cauliflower", 0.48, 0),
                ("Petals", 0.6, 0.6), ("Star", 0.2, 0.85), ("Lanterns", 0.4902, 0.0027),
                ("Butterfly", 0.62, -0.143), ("Hooks", -0.302, 0.463), ("Cross", -0.76, 0.2),
                ("Snowflake", 0.71, 0.446), ("Shuriken", -0.86, 0.153), ("Mosaic", 0.528, 0.578),
            ]
        ),
        // The usual sign is a plus, but then it is upside down, as the imaginary axis points up here.
        famous(
            .burningShip, "Burning Ship", "(abs(re(z)) - i abs(im(z)))^2 + c",
            CGRect(x: -2.2, y: -0.7, width: 3.5, height: 2.6),
            places: [
                ("Armada", -1.755, 0.03, 0.1), ("Lone Ship", -1.862, 0.005, 0.04),
                ("Tall Masts", -1.941, 0.002, 0.01), ("Smoke", -1, 1, 0.6), ("Bow", 0.9, 1.4, 0.6),
                ("Full Sail", -1.625, 0.01, 0.05), ("Anchor", 0.98, 1.208, 0.126),
                ("Keel", 0.7545, 1.0985, 0.116), ("Sea Spray", 0.2415, 1.15, 0.188),
                ("Ripples", -0.52, -0.06, 0.0386), ("Harpoon", 0.7894, 1.126, 0.0058),
            ],
            juliaPlaces: [
                ("Shield", 0.3, 0.9), ("Lens", -1.2, 0.3), ("Lace", -0.6, 0.9),
                ("Snowflake", -1.755, 0.03), ("Needle", -1.6, 0), ("Mask", 0.435, 0.652),
                ("Beetle", 0.335, 0.493), ("Frog", 0.475, 0.732), ("Filigree", 0.876, 1.534),
                ("Totem", 0.734, 1.08), ("Medallion", -0.731, 0.873), ("Tapestry", 0.574, 1.274),
            ]
        ),
        famous(
            .tricorn, "Tricorn", "conj(z)^2 + c", CGRect(x: -2.25, y: -1.95, width: 3.5, height: 3.9),
            places: [
                ("Mini Tricorn", -1.755, 0, 0.12), ("Antenna", -1.4, 0, 0.5),
                ("Feathers", 0.26, 0.55, 0.25), ("Lightning", -1.12, 0.18, 0.08),
                ("Stingray", 0.8637, -1.5169, 0.1), ("Thorns", 0.6981, 1.2065, 0.0535),
                ("Claw", 0.646, -0.895, 0.205), ("Reeds", 0.5296, -1.0685, 0.18),
                ("Bramble", -1.1891, 0.0752, 0.0716), ("Strata", -0.6163, -0.0669, 0.033),
                ("Bay", 0.8736, 1.5162, 0.0143),
            ],
            juliaPlaces: [
                ("Rabbit", 0.4, 0.75), ("Airplane", -1.3, 0), ("Dragon", -1, 0.1), ("Islands", -0.7, 0.15),
                ("Cradle", 0.37, 0.509), ("Lantern", -0.585, -0.054), ("Serpent", -0.77, 0.095),
                ("Pebbles", 0.29, 0.388), ("Centipede", 0.645, 0.865), ("Barbed Wire", -1.199, -0.075),
                ("Embers", 0.256, 0.539), ("Spear", 0.636, 1.161),
            ]
        ),
        // Newton's method for (z − 1)(z² + z + c). For c = 1 that is z³ − 1, the usual example. Adding 1
        // before taking it away again would lose the digits of a small z.
        famous(
            .newton, "Newton", "(2z^3 + c)/(c - 1 + 3z^2)",
            CGRect(x: -2.35, y: -2.1, width: 3.9, height: 4.2),
            places: [
                ("Beetle", 0.12, 1.72, 0.6), ("Mini Mandelbrot", 0.31, 1.63, 0.12), ("Pearls", 0.6, 0, 0.8),
                ("Fish", 0.48, 0, 0.08), ("Leaf", -1.43, 1.32, 0.15), ("Junction", 1, 0, 0.3),
                ("Stained Glass", 0.285, 1.6, 0.015), ("Cusp", 0.34, 1.625, 0.012),
                ("Valley", 0.272, 1.655, 0.012), ("Totem", 1.119, 0.566, 0.03),
                ("Tulips", 0.345, 1.607, 0.02),
            ],
            juliaPlaces: [
                ("Cube Roots", 1, 0), ("Diamonds", 0.31, 1.63), ("Beads", 0.5, 0),
                ("Honeycomb", 0.96, 1.1), ("River", 3, 0), ("Droplets", 0.27, 0.01),
                ("Loops", -1, 0.5), ("Stained Glass", -1.35, 1.375), ("Vines", 1.2, 0.2),
                ("Web", 0.272, 1.655), ("Kites", -0.2, 1.9), ("Coast", 0.25, 0),
            ]
        ),
    ]

    private static func syntax(_ text: String) -> MathSyntax {
        guard let syntax = try? MathSyntax(parsingComplex: text) else {
            preconditionFailure("“\(text)” can’t be read")
        }
        return syntax
    }

    /// - Parameter places: Besides the whole set, with their center and width.
    private static func famous(
        _ id: ID, _ name: String, _ text: String, _ bounds: CGRect,
        places: [(name: String, re: Double, im: Double, width: Double)],
        juliaPlaces: [(name: String, re: Double, im: Double)]
    ) -> FractalFormula {
        let syntax = syntax(text)
        let rule = FractalRule(program: FractalProgram(syntax), start: .zero, bounds: bounds)
        return FractalFormula(
            id: id, name: name, text: text, syntax: syntax, rule: rule,
            places: FractalPlace.places(in: rule, places),
            juliaPlaces: FractalPlace.juliaSets(of: rule, juliaPlaces)
        )
    }

    // MARK: One's own

    static func saved(_ saved: SavedFormula) throws(MathExpression.ParseError) -> FractalFormula {
        let start = try start(parsing: saved.start), syntax = try syntax(parsing: saved.text)
        let rule = FractalRule(
            program: FractalProgram(syntax), start: start,
            bounds: CGRect(x: -3, y: -2.25, width: 6, height: 4.5)
        )
        return FractalFormula(
            id: .saved(saved.id), name: saved.name, text: saved.text, syntax: syntax, rule: rule,
            places: [.whole(FractalSet(rule: rule))], juliaPlaces: [], startText: saved.start,
            savedPoint: saved.point
        )
    }

    /// That of the next z.
    static func syntax(parsing text: String) throws(MathExpression.ParseError) -> MathSyntax {
        let syntax = try MathSyntax(parsingComplex: text)
        guard syntax.variables.contains("z") else {
            throw .init(message: "Use z, so that each step goes on from the last")
        }
        return syntax
    }

    /// A number such as `1/2` or `i`.
    static func start(parsing text: String) throws(MathExpression.ParseError) -> Complex {
        // The parser's own messages are about formulas.
        guard let syntax = try? MathSyntax(parsingComplex: text), !syntax.hasVariable else {
            throw .notAComplexNumber
        }
        let value = FractalProgram(syntax).value(z: .zero, c: .zero)
        guard value.re.isFinite, value.im.isFinite else { throw .notAComplexNumber }
        return value
    }
}

private nonisolated extension MathExpression.ParseError {
    static let notAComplexNumber = Self(message: "Enter a number, like 1/2 or i")
}
