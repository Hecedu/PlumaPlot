//
//  GraphSearch.swift
//  PlumaPlot
//

import SwiftUI

/// What the search panel is looking for.
struct GraphSearch {
    enum Kind: CaseIterable {
        case value, maximum, minimum, yIntercept, intersection

        func title(for dimensions: GraphDimensions) -> String {
            switch self {
            case .value: "Value"
            case .maximum: "Max"
            case .minimum: "Min"
            case .yIntercept: dimensions == .three ? "Z Intercept" : "Y Intercept"
            case .intersection: "Intersection"
            }
        }

        /// Whether picking this search moves the view to its result.
        var centersRightAway: Bool { self == .yIntercept || self == .intersection }

        /// Whether this is Max or Min. Their results are always those of the current view, unless
        /// a range is given.
        var isExtremum: Bool { self == .maximum || self == .minimum }

        /// What Max or Min looks for. Not for other kinds.
        var extremum: Extremum { self == .maximum ? .maximum : .minimum }
    }

    // Controls also write back values that haven't changed, such as text fields losing focus.
    var kind: Kind { didSet { if kind != oldValue { startOver() } } }
    /// Where to find the value, as typed.
    var inputText = ""
    /// The second variable on the 3D graph.
    var secondInputText = ""
    /// Whether Max and Min search a typed range instead of the visible part.
    var usesRange = false { didSet { if usesRange != oldValue { page = 0 } } }
    var range = TypedRange() { didSet { if range != oldValue { startOver() } } }
    /// Of the second variable on the 3D graph.
    var secondRange = TypedRange() { didSet { if secondRange != oldValue { startOver() } } }
    /// The chosen functions. They may have been hidden or removed since; see `selection(in:)`.
    var firstID: PlottedFunction.ID? { didSet { if firstID != oldValue { startOver() } } }
    var secondID: PlottedFunction.ID? { didSet { if secondID != oldValue { startOver() } } }

    /// The page of results to show, counting from 0.
    var page = 0

    /// A range is only searched on request. This is the result, and the function it is for.
    var rangeResult: (function: PlottedFunction, outcome: SearchOutcome)?

    /// Centering on a result changes what is in view, and so could change the results. They stay
    /// those of the view that was searched until the user moves away.
    private var heldView: (searched: GraphViewport, size: CGSize, shown: GraphViewport)?
    /// The same for the 3D graph.
    var heldRegion: (searched: SpaceRegion, shown: SpaceRegion)?

    init(kind: Kind = .value) {
        self.kind = kind
    }

    private mutating func startOver() {
        heldView = nil
        heldRegion = nil
        rangeResult = nil
        page = 0
    }

    /// The held one keeps its size. Otherwise, opening the sidebar could drop the result in the middle.
    private func searchedView(for viewport: GraphViewport, size: CGSize) -> (GraphViewport, CGSize) {
        if let heldView, heldView.shown == viewport { return (heldView.searched, heldView.size) }
        return (viewport, size)
    }

    /// Moves the view to a result, keeping the current results except for Max and Min.
    mutating func center(on point: SearchPoint, viewport: inout GraphViewport, size: CGSize) {
        let (searched, searchedSize) = searchedView(for: viewport, size: size)
        viewport.center(on: CGPoint(x: point.x, y: point.y))
        heldView = kind.isExtremum ? nil : (searched, searchedSize, viewport)
    }

    /// Moves the view to the result closest to the origin, if there is any.
    mutating func centerOnResult(
        in functions: [PlottedFunction], viewport: inout GraphViewport, size: CGSize
    ) {
        let outcome = outcome(in: functions, viewport: viewport, size: size)
        guard let index = outcome.indexClosestToOrigin else { return }
        center(on: outcome.points[index], viewport: &viewport, size: size)
        page = index / SearchOutcome.pointsPerPage
    }

    /// Goes back to searching the current view, unless centering is what led there.
    mutating func releaseResults(unlessShowing viewport: GraphViewport? = nil) {
        if heldView?.shown != viewport { heldView = nil }
    }

    /// The functions to choose from: those on the graph, and those being typed. Inequalities,
    /// points and sliders can't be searched.
    func candidates(in functions: [PlottedFunction]) -> [PlottedFunction] {
        functions.filter { $0.isVisible && !$0.isBlank && $0.isSearchable }
    }

    /// The functions to search, falling back to the first ones available.
    func selection(
        in functions: [PlottedFunction]
    ) -> (first: PlottedFunction?, second: PlottedFunction?) {
        let candidates = candidates(in: functions)
        let first = candidates.first { $0.id == firstID } ?? candidates.first
        let others = candidates.filter { $0.id != first?.id }
        return (first, others.first { $0.id == secondID } ?? others.first)
    }

    /// That of the function that is searched, unless there are two.
    func markerColor(in functions: [PlottedFunction]) -> Color {
        kind == .intersection ? .primary : selection(in: functions).first?.color ?? .primary
    }

    /// Whether there are too few functions to search.
    func needsFunction(in functions: [PlottedFunction]) -> Bool {
        candidates(in: functions).count < (kind == .intersection ? 2 : 1)
    }

    /// Says what is missing, and that hidden functions don't count.
    func missingFunction(_ name: String, in functions: [PlottedFunction]) -> SearchOutcome {
        let hasHidden = functions.contains { !$0.isVisible && !$0.isBlank && $0.isSearchable }
        return SearchOutcome(message: hasHidden ? "Show or add \(name)" : "Enter \(name) first")
    }

    /// Whether to search a range, which waits for `searchRange`.
    var isRangeSearch: Bool { kind.isExtremum && usesRange }

    /// The typed range, to show it on the graph even before it is searched.
    func shownRange(in functions: [PlottedFunction]) -> GraphRange? {
        guard isRangeSearch, let expression = selection(in: functions).first?.expression else {
            return nil
        }
        let ends = [range.start, range.end].map { try? ConstantText.value(of: $0) }
        return GraphRange(axis: expression.inputAxis, start: ends[0], end: ends[1])
    }

    /// Looks for the max or min in the typed range.
    mutating func searchRange(
        in functions: [PlottedFunction], viewport: GraphViewport, size: CGSize
    ) {
        guard isRangeSearch, let function = selection(in: functions).first,
              let expression = function.expression
        else { return }
        page = 0
        rangeResult = (function, SearchOutcome { () throws(MathExpression.ParseError) in
            CurveAnalyzer(viewport: viewport, size: size)
                .extrema(kind.extremum, of: expression, in: try range.parsed())
        })
    }

    /// What was found in the typed range. Missing until it is searched, and once anything has changed since.
    func rangeOutcome(in functions: [PlottedFunction]) -> SearchOutcome? {
        guard let function = selection(in: functions).first, let (searched, outcome) = rangeResult,
              searched.id == function.id, searched.content == function.content,
              searched.sliderValues == function.sliderValues
        else { return nil }
        return outcome
    }

    /// - Parameter size: That of the part in view, which the viewport is for.
    func outcome(
        in functions: [PlottedFunction], viewport: GraphViewport, size: CGSize
    ) -> SearchOutcome {
        let (first, second) = selection(in: functions)
        guard let first else { return missingFunction("a function", in: functions) }
        guard let statement = first.statement else { return .brokenFunction }
        let (viewport, size) = searchedView(for: viewport, size: size)
        let analyzer = CurveAnalyzer(viewport: viewport, size: size)
        let equationSearch = EquationSearch(viewport: viewport, size: size)

        switch kind {
        case .value:
            guard !inputText.isBlank else { return SearchOutcome() }
            return SearchOutcome { () throws(MathExpression.ParseError) in
                let input = try MathExpression.constant(parsing: inputText)
                return switch statement {
                case .function(let expression): analyzer.value(of: expression, at: input)
                case .polar(let curve): equationSearch.point(on: curve, at: input)
                case .parametric(let curve): equationSearch.point(on: curve, at: input)
                case .equation(let equation): equationSearch.points(on: equation, at: input)
                case .relation(let relation): equationSearch.points(on: relation, atX: input)
                case .points, .slider, .inequality, .space: .brokenFunction
                }
            }
        case .maximum, .minimum:
            if statement.curve != nil { return .onlyValue }
            guard case .function(let expression) = statement else { return .onlyFunctionsHaveExtrema }
            if usesRange { return rangeOutcome(in: functions) ?? SearchOutcome() }
            return analyzer.extrema(kind.extremum, of: expression)
        case .yIntercept:
            return switch statement {
            case .function(let expression): analyzer.yIntercepts(of: expression)
            case .polar, .parametric: .onlyValue
            case .equation(let equation): equationSearch.yIntercepts(of: equation)
            case .relation(let relation): equationSearch.points(on: relation, atX: 0)
            case .points, .slider, .inequality, .space: .brokenFunction
            }
        case .intersection:
            guard let second else { return missingFunction("a second function", in: functions) }
            guard let other = second.statement else { return .brokenFunction }
            return equationSearch.intersections(of: statement, and: other)
        }
    }
}

/// Where a range starts and ends, as typed.
struct TypedRange: Equatable {
    var start = ""
    var end = ""

    func parsed() throws(MathExpression.ParseError) -> ClosedRange<Double> {
        guard !start.isBlank, !end.isBlank else {
            throw .init(message: "Enter where the range starts and ends")
        }
        let (first, last) = (try ConstantText.value(of: start), try ConstantText.value(of: end))
        guard first < last else { throw .init(message: "The range has to end after it starts") }
        return first...last
    }
}

extension SearchOutcome {
    static let brokenFunction = SearchOutcome(message: "This function has an error")
    static let onlyFunctionsHaveExtrema = SearchOutcome(
        message: "Only functions have a max or min, not equations"
    )

    /// What a search finds, or what is wrong with the numbers typed for it.
    init(_ search: () throws(MathExpression.ParseError) -> SearchOutcome) {
        do {
            self = try search()
        } catch {
            self = SearchOutcome(message: error.message)
        }
    }
}
