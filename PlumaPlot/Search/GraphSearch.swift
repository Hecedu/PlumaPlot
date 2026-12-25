//
//  GraphSearch.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// What the search panel is looking for.
struct GraphSearch {
    enum Kind: CaseIterable {
        case value, maximum, minimum, yIntercept, intersection

        var title: String {
            switch self {
            case .value: "Value"
            case .maximum: "Max"
            case .minimum: "Min"
            case .yIntercept: "Y Intercept"
            case .intersection: "Intersection"
            }
        }

        /// Whether picking this search moves the view to its result.
        var centersRightAway: Bool { self == .yIntercept || self == .intersection }

        /// Whether this is Max or Min. Their results are always those of the current view, unless
        /// a range is given.
        var isExtremum: Bool { self == .maximum || self == .minimum }
    }

    // Controls also write back values that haven't changed, such as text fields losing focus.
    var kind: Kind { didSet { if kind != oldValue { startOver() } } }
    /// Where to find the value, as typed.
    var inputText = ""
    /// Whether Max and Min search a typed range instead of the visible part.
    var usesRange = false { didSet { if usesRange != oldValue { page = 0 } } }
    var rangeStart = "" { didSet { if rangeStart != oldValue { startOver() } } }
    var rangeEnd = "" { didSet { if rangeEnd != oldValue { startOver() } } }
    /// The chosen functions. They may have been hidden or removed since; see `selection(in:)`.
    var firstID: PlottedFunction.ID? { didSet { if firstID != oldValue { startOver() } } }
    var secondID: PlottedFunction.ID? { didSet { if secondID != oldValue { startOver() } } }

    /// The page of results to show, counting from 0.
    var page = 0

    /// A range is only searched on request. This is the result, and the function it is for.
    private var rangeResult: (function: PlottedFunction, outcome: SearchOutcome)?

    /// Centering on a result changes what is in view, and so could change the results. They stay
    /// those of the view that was searched until the user moves away.
    private var heldView: (searched: GraphViewport, shown: GraphViewport)?

    init(kind: Kind = .value) {
        self.kind = kind
    }

    private mutating func startOver() {
        heldView = nil
        rangeResult = nil
        page = 0
    }

    private func searchedView(for viewport: GraphViewport) -> GraphViewport {
        if let heldView, heldView.shown == viewport { heldView.searched } else { viewport }
    }

    /// Moves the view to a result, keeping the current results except for Max and Min.
    mutating func center(on point: SearchPoint, viewport: inout GraphViewport) {
        let searched = searchedView(for: viewport)
        viewport.center(on: CGPoint(x: point.x, y: point.y))
        heldView = kind.isExtremum ? nil : (searched, viewport)
    }

    /// Moves the view to the result closest to the origin, if there is any.
    mutating func centerOnResult(
        in functions: [PlottedFunction], viewport: inout GraphViewport, size: CGSize
    ) {
        let outcome = outcome(in: functions, viewport: viewport, size: size)
        guard let point = outcome.pointClosestToOrigin,
              let index = outcome.points.firstIndex(of: point)
        else { return }
        center(on: point, viewport: &viewport)
        page = index / SearchOutcome.pointsPerPage
    }

    /// Goes back to searching the current view, unless centering is what led there.
    mutating func releaseResults(unlessShowing viewport: GraphViewport? = nil) {
        if viewport == nil || heldView?.shown != viewport { heldView = nil }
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

    /// Whether there are too few functions to search.
    func needsFunction(in functions: [PlottedFunction]) -> Bool {
        candidates(in: functions).count < (kind == .intersection ? 2 : 1)
    }

    /// Says what is missing, and that hidden functions don't count.
    private func missingFunction(_ name: String, in functions: [PlottedFunction]) -> SearchOutcome {
        let hasHidden = functions.contains { !$0.isVisible && !$0.isBlank && $0.isSearchable }
        return SearchOutcome(message: hasHidden ? "Show or add \(name)" : "Enter \(name) first")
    }

    private func range() throws(MathExpression.ParseError) -> ClosedRange<Double> {
        guard ![rangeStart, rangeEnd].contains(where: { $0.allSatisfy(\.isWhitespace) }) else {
            throw .init(message: "Enter where the range starts and ends")
        }
        let start = try MathExpression.constant(parsing: rangeStart)
        let end = try MathExpression.constant(parsing: rangeEnd)
        guard start.isFinite, end.isFinite else { throw .notANumber }
        guard start < end else { throw .init(message: "The range has to end after it starts") }
        return start...end
    }

    /// Whether to search a range, which waits for `searchRange`.
    var isRangeSearch: Bool { kind.isExtremum && usesRange }

    /// The typed range, to show it on the graph even before it is searched.
    func shownRange(in functions: [PlottedFunction]) -> GraphRange? {
        guard isRangeSearch, let expression = selection(in: functions).first?.expression else {
            return nil
        }
        let ends = [rangeStart, rangeEnd].map { text in
            (try? MathExpression.constant(parsing: text)).flatMap { $0.isFinite ? $0 : nil }
        }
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
        let outcome: SearchOutcome
        do {
            outcome = CurveAnalyzer(viewport: viewport, size: size).extrema(
                kind == .maximum ? .maximum : .minimum, of: expression, in: try range()
            )
        } catch {
            outcome = SearchOutcome(message: error.message)
        }
        rangeResult = (function, outcome)
    }

    /// Whether the typed range has been searched, and nothing has changed since.
    func hasRangeResults(in functions: [PlottedFunction]) -> Bool {
        let function = selection(in: functions).first
        guard let function, let searched = rangeResult?.function else { return false }
        return searched.id == function.id && searched.content == function.content
            && searched.parameters == function.parameters
    }

    func outcome(
        in functions: [PlottedFunction], viewport: GraphViewport, size: CGSize
    ) -> SearchOutcome {
        let (first, second) = selection(in: functions)
        guard let first else { return missingFunction("a function", in: functions) }
        guard let statement = first.statement else { return .brokenFunction }
        let viewport = searchedView(for: viewport)
        let analyzer = CurveAnalyzer(viewport: viewport, size: size)
        let equationSearch = EquationSearch(viewport: viewport, size: size)

        switch kind {
        case .value:
            guard !inputText.allSatisfy(\.isWhitespace) else { return SearchOutcome() }
            do {
                let input = try MathExpression.constant(parsing: inputText)
                return switch statement {
                case .function(let expression): analyzer.value(of: expression, at: input)
                case .polar(let curve): equationSearch.point(on: curve, at: input)
                case .parametric(let curve): equationSearch.point(on: curve, at: input)
                case .equation(let equation): equationSearch.points(on: equation, at: input)
                case .relation(let relation): equationSearch.points(on: relation, atX: input)
                case .points, .slider, .inequality: .brokenFunction
                }
            } catch {
                return SearchOutcome(message: error.message)
            }
        case .maximum, .minimum:
            if statement.curve != nil { return .onlyValue }
            guard case .function(let expression) = statement else {
                return SearchOutcome(message: "Only functions have a max or min, not equations")
            }
            guard usesRange else {
                return analyzer.extrema(kind == .maximum ? .maximum : .minimum, of: expression)
            }
            guard let rangeResult, hasRangeResults(in: functions) else { return SearchOutcome() }
            return rangeResult.outcome
        case .yIntercept:
            return switch statement {
            case .function(let expression): analyzer.yIntercepts(of: expression)
            case .polar, .parametric: .onlyValue
            case .equation(let equation): equationSearch.yIntercepts(of: equation)
            case .relation(let relation): equationSearch.points(on: relation, atX: 0)
            case .points, .slider, .inequality: .brokenFunction
            }
        case .intersection:
            guard let second else { return missingFunction("a second function", in: functions) }
            guard let other = second.statement else { return .brokenFunction }
            return equationSearch.intersections(of: statement, and: other)
        }
    }
}

private extension SearchOutcome {
    static let brokenFunction = SearchOutcome(message: "This function has an error")
}
