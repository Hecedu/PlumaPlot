import CoreGraphics
import Testing
@testable import PlumaPlot

// Everything on the 2D graph is in a view of 800 by 600 points, at 60 points per unit unless zoomed, with
// (0, 0) at (400, 300).
nonisolated let viewSize = CGSize(width: 800, height: 600)

extension PlottedFunction {
    init(_ text: String, colorIndex: Int = 0, dimensions: GraphDimensions = .two) {
        // The text of `self` wouldn't be read here, as initializers don't call observers.
        var function = PlottedFunction(colorIndex: colorIndex, dimensions: dimensions)
        function.text = text
        self = function
    }
}

/// One row for each text, in the colors of the palette.
func functions(_ texts: [String], dimensions: GraphDimensions = .two) -> [PlottedFunction] {
    texts.enumerated().map { PlottedFunction($1, colorIndex: $0, dimensions: dimensions) }
}

func functions(_ texts: String..., dimensions: GraphDimensions = .two) -> [PlottedFunction] {
    functions(texts, dimensions: dimensions)
}

/// What a search finds on the 2D graph.
func outcome(
    _ kind: GraphSearch.Kind, _ functions: [PlottedFunction], input: String = ""
) -> SearchOutcome {
    var search = GraphSearch(kind: kind)
    search.inputText = input
    return search.outcome(in: functions, viewport: GraphViewport(), size: viewSize)
}

/// Where a curve is held at the end of a drag. Nothing if there is no curve at its start.
func trace(_ text: String, from start: CGPoint, to end: CGPoint) -> CurveTracer.TracedPoint? {
    let functions = functions(text), tracer = CurveTracer(viewport: GraphViewport(), size: viewSize)
    guard var trace = tracer.grab(at: start, in: functions) else { return nil }
    trace.pointer = end
    return tracer.point(for: trace, in: functions)
}

/// For an equation in x and y, or an inequality.
func contourFinder(
    _ text: String, viewport: GraphViewport = GraphViewport(), size: CGSize = viewSize
) throws -> ContourFinder {
    try #require(ContourFinder(statement: MathStatement(parsing: text), viewport: viewport, size: size))
}

func contour(_ text: String, zoom: Double = 1, size: CGSize = viewSize) throws -> Contour {
    try contourFinder(text, viewport: GraphViewport(center: .zero, scale: 60 * zoom), size: size).contour()
}

/// What a statement holds, such as the `PolarFunction` of a polar curve, if it is of that kind.
nonisolated func content<Content>(of statement: Any) throws -> Content {
    guard let content = Mirror(reflecting: statement).children.first?.value as? Content else {
        throw MathExpression.ParseError(message: "\(statement) isn’t a \(Content.self)")
    }
    return content
}

func polar(_ text: String) throws -> PolarFunction { try content(of: MathStatement(parsing: text)) }

extension [CGPoint] {
    /// Along the lines from each point to the next.
    var pathLength: Double {
        zip(self, dropFirst()).map { $0.distance(to: $1) }.reduce(0, +)
    }
}
