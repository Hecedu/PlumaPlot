import CoreGraphics
import Testing
@testable import PlumaPlot

struct GraphSearchTests {
    func functions(_ texts: String...) -> [PlottedFunction] {
        texts.map { text in
            var function = PlottedFunction(colorIndex: 0)
            function.text = text
            return function
        }
    }

    func outcome(_ search: GraphSearch, _ functions: [PlottedFunction]) -> SearchOutcome {
        search.outcome(
            in: functions, viewport: GraphViewport(), size: CGSize(width: 800, height: 600)
        )
    }

    @Test func eachKindRunsItsSearch() {
        let functions = functions("x^3 - 3x", "2")
        var search = GraphSearch()
        search.kind = .value
        search.inputText = "2"
        #expect(outcome(search, functions).points == [SearchPoint(x: 2, y: 2)])
        search.kind = .maximum
        #expect(outcome(search, functions).points == [SearchPoint(x: -1, y: 2)])
        search.kind = .minimum
        #expect(outcome(search, functions).points == [SearchPoint(x: 1, y: -2)])
        search.kind = .yIntercept
        #expect(outcome(search, functions).points == [SearchPoint(x: 0, y: 0)])
        search.kind = .intersection
        #expect(outcome(search, functions).points == [SearchPoint(x: -1, y: 2), SearchPoint(x: 2, y: 2)])
    }

    @Test func missingInputIsExplained() {
        var search = GraphSearch()
        search.kind = .maximum
        #expect(outcome(search, functions("")).message == "Enter a function first")
        #expect(outcome(search, functions("x +")).message == "This function has an error")
        search.kind = .intersection
        #expect(outcome(search, functions("x")).message == "Enter a second function first")
        #expect(outcome(search, functions("x", "x +")).message == "This function has an error")
        search.kind = .value
        #expect(outcome(search, functions("x")) == SearchOutcome())
        // The message is about the number, not the function.
        for text in ["2x", "pi/", "(2", "2 $", "abc"] {
            search.inputText = text
            #expect(outcome(search, functions("x")).message == "Enter a number, like 2 or pi/2")
        }
    }

    @Test func missingFunctionsAreOffered() {
        var search = GraphSearch()
        #expect(search.needsFunction(in: functions("")))
        #expect(!search.needsFunction(in: functions("x")))
        // An error is fixed in the function, not by adding another.
        #expect(!search.needsFunction(in: functions("x +")))
        search.kind = .intersection
        #expect(search.needsFunction(in: functions("x", "")))
        #expect(!search.needsFunction(in: functions("x", "2")))
    }

    @Test func hiddenFunctionsAreMentioned() {
        var functions = functions("x", "2")
        functions[1].isVisible = false
        var search = GraphSearch(kind: .intersection)
        #expect(outcome(search, functions).message == "Show or add a second function")
        functions[0].isVisible = false
        search.kind = .maximum
        #expect(outcome(search, functions).message == "Show or add a function")
    }

    @Test func selectionIsFoundAgain() {
        let points = [SearchPoint(x: 1, y: 2), SearchPoint(x: 1.001, y: 2), SearchPoint(x: 3, y: 2)]
        let outcome = SearchOutcome(points: points)
        #expect(outcome.point(near: SearchPoint(x: 1.0009, y: 2), within: 0.01) == points[1])
        #expect(outcome.point(near: SearchPoint(x: 2, y: 2), within: 0.01) == nil)
        #expect(outcome.point(near: nil, within: 0.01) == nil)
    }

    @Test func copiedNumbersCanBePastedAnywhere() {
        let point = SearchPoint(x: -1.5, y: 2)
        let format = CurveAnalyzer(viewport: GraphViewport(), size: size).formatted
        #expect(format(point.x) == "−1.5")
        #expect(point.copyText(format: format) == "(-1.5, 2)")
    }

    // MARK: Range

    func searchRange(
        _ start: String, _ end: String, _ functions: [PlottedFunction]
    ) -> SearchOutcome {
        var search = GraphSearch(kind: .maximum)
        search.usesRange = true
        (search.rangeStart, search.rangeEnd) = (start, end)
        search.searchRange(in: functions, viewport: GraphViewport(), size: size)
        return outcome(search, functions)
    }

    @Test func rangeInputIsChecked() {
        let functions = functions("x^2")
        #expect(searchRange("0", "2pi/pi", functions).points == [SearchPoint(x: 2, y: 4)])
        #expect(searchRange("", "", functions).message == "Enter where the range starts and ends")
        #expect(searchRange("0", "", functions).message == "Enter where the range starts and ends")
        #expect(searchRange("3", "2", functions).message == "The range has to end after it starts")
        #expect(searchRange("x", "2", functions).message == "Enter a number, like 2 or pi/2")
        #expect(searchRange("-1/0", "2", functions).message == "Enter a number, like 2 or pi/2")
    }

    @Test func theTypedRangeIsShown() {
        var search = GraphSearch(kind: .minimum)
        (search.rangeStart, search.rangeEnd) = ("1", "pi/")
        #expect(search.shownRange(in: functions("x")) == nil)
        search.usesRange = true
        #expect(search.shownRange(in: functions("x"))
            == GraphRange(axis: .horizontal, start: 1, end: nil))
        search.rangeEnd = "4/2"
        #expect(search.shownRange(in: functions("x"))
            == GraphRange(axis: .horizontal, start: 1, end: 2))
        #expect(search.shownRange(in: functions("x = y^2"))
            == GraphRange(axis: .vertical, start: 1, end: 2))
        #expect(search.shownRange(in: functions("")) == nil)
        search.rangeEnd = "1/0"
        #expect(search.shownRange(in: functions("x"))?.end == nil)
        // Other searches don't use the range.
        search.kind = .value
        #expect(search.shownRange(in: functions("x")) == nil)
    }

    /// At 60 points per unit, with (0, 0) at (400, 300).
    @Test func theShownRangeIsPlacedOnTheGraph() {
        func frame(_ axis: MathExpression.Axis, _ start: Double?, _ end: Double?) -> CGRect? {
            GraphRange(axis: axis, start: start, end: end).frame(in: GraphViewport(), size: size)
        }
        #expect(frame(.horizontal, 0, 2) == CGRect(x: 400, y: 0, width: 120, height: 600))
        #expect(frame(.vertical, 1, 2) == CGRect(x: 0, y: 180, width: 800, height: 60))
        #expect(frame(.horizontal, -1e300, 1e300) == CGRect(x: -10, y: 0, width: 820, height: 600))
        #expect(frame(.horizontal, 2, 1) == nil)
        #expect(frame(.horizontal, 2, nil) == nil)
        let edges = GraphRange(axis: .vertical, start: 1, end: nil)
            .edges(in: GraphViewport(), size: size)
        #expect(edges == [[CGPoint(x: 0, y: 240), CGPoint(x: 800, y: 240)]])
    }

    @Test func aRangeIsOnlySearchedOnRequest() {
        var functions = functions("x^2", "x")
        var search = GraphSearch(kind: .maximum)
        search.usesRange = true
        (search.rangeStart, search.rangeEnd) = ("0", "2")
        #expect(outcome(search, functions) == SearchOutcome())
        #expect(!search.hasRangeResults(in: functions))

        search.searchRange(in: functions, viewport: GraphViewport(), size: size)
        let found = SearchOutcome(points: [SearchPoint(x: 2, y: 4)])
        #expect(outcome(search, functions) == found)
        #expect(search.hasRangeResults(in: functions))
        // Moving the view and editing other functions make no difference.
        var viewport = GraphViewport()
        viewport.pan(by: CGSize(width: 5000, height: 0))
        #expect(outcome(search, functions, viewport) == found)
        functions[1].text = "3x"
        #expect(outcome(search, functions) == found)

        // Text fields write their text back when they lose focus.
        search.page = 1
        (search.rangeStart, search.rangeEnd) = (search.rangeStart, search.rangeEnd)
        (search.kind, search.firstID) = (search.kind, search.firstID)
        search.usesRange = true
        #expect(outcome(search, functions) == found)
        #expect(search.page == 1)

        // Results never outlive what they are for.
        let changes: [(inout GraphSearch, inout [PlottedFunction]) -> Void] = [
            { search, _ in search.rangeStart = "1" },
            { search, _ in search.rangeEnd = "3" },
            { search, _ in search.kind = .minimum },
            { search, functions in search.firstID = functions[1].id },
            { _, functions in functions[0].text = "x^3" },
            { _, functions in functions[0].isVisible = false },
        ]
        for change in changes {
            var (changedSearch, changedFunctions) = (search, functions)
            change(&changedSearch, &changedFunctions)
            #expect(outcome(changedSearch, changedFunctions) == SearchOutcome())
        }

        // Other searches don't use the range.
        search.usesRange = false
        #expect(outcome(search, functions).message == "No maximum in view. Goes higher at the edge")
    }

    // MARK: Pages

    @Test func resultsArePaged() {
        let outcome = SearchOutcome(points: (0..<14).map { SearchPoint(x: Double($0), y: 0) })
        #expect(outcome.pageCount == 3)
        #expect(outcome.indices(onPage: 0) == 0..<6)
        #expect(outcome.indices(onPage: 2) == 12..<14)
        // The list can get shorter while a later page is open.
        #expect(outcome.indices(onPage: 9) == 12..<14)
        #expect(SearchOutcome().pageCount == 1)
        #expect(SearchOutcome().indices(onPage: 0) == 0..<0)
    }

    @Test func aNewSearchStartsOnTheFirstPage() {
        var search = GraphSearch(kind: .maximum)
        search.page = 3
        search.kind = .minimum
        #expect(search.page == 0)
    }

    @Test func centeringOpensThePageOfTheResult() throws {
        let functions = functions("sin(x)", "0")
        var viewport = GraphViewport()
        viewport.zoom(by: 0.1)
        var search = GraphSearch(kind: .intersection)
        search.centerOnResult(in: functions, viewport: &viewport, size: size)
        let found = outcome(search, functions, viewport)
        #expect(search.page > 0)
        #expect(found.points[found.indices(onPage: search.page)].contains(SearchPoint(x: 0, y: 0)))
    }

    @Test func emptyAndHiddenFunctionsAreNotSearched() {
        var functions = functions("", "x", "2x")
        functions[1].isVisible = false
        #expect(GraphSearch().candidates(in: functions).map(\.text) == ["2x"])
    }

    /// The choice survives while its function is hidden or removed, but isn't used.
    @Test func fallsBackWhenTheChosenFunctionIsGone() {
        var functions = functions("x", "2x", "3x")
        var search = GraphSearch()
        #expect(search.selection(in: functions).first?.text == "x")
        #expect(search.selection(in: functions).second?.text == "2x")
        search.firstID = functions[1].id
        #expect(search.selection(in: functions).first?.text == "2x")
        #expect(search.selection(in: functions).second?.text == "x")
        functions[1].isVisible = false
        #expect(search.selection(in: functions).first?.text == "x")
        functions[1].isVisible = true
        #expect(search.selection(in: functions).first?.text == "2x")
        functions.remove(at: 1)
        #expect(search.selection(in: functions).first?.text == "x")
        #expect(search.selection(in: []).first == nil)
    }

    @Test func aCurveIsNeverIntersectedWithItself() {
        let functions = functions("x", "2x")
        var search = GraphSearch()
        search.firstID = functions[1].id
        search.secondID = functions[1].id
        #expect(search.selection(in: functions).second?.text == "x")
    }

    // MARK: Centering

    let size = CGSize(width: 800, height: 600)

    @Test func centersOnTheResultClosestToTheOrigin() {
        let functions = functions("(x - 1)^2", "x + 1")
        var viewport = GraphViewport()
        var search = GraphSearch()
        search.kind = .intersection
        search.centerOnResult(in: functions, viewport: &viewport, size: size)
        #expect(viewport.center == CGPoint(x: 0, y: 1))
    }

    @Test func equallyCloseResultsPreferTheFirst() {
        var viewport = GraphViewport()
        var search = GraphSearch()
        search.kind = .intersection
        search.centerOnResult(in: functions("x^2", "2"), viewport: &viewport, size: size)
        #expect(viewport.center.x < 0)
    }

    @Test func staysPutWithoutAResult() {
        var viewport = GraphViewport()
        var search = GraphSearch(kind: .intersection)
        search.centerOnResult(in: functions("x", "x + 1"), viewport: &viewport, size: size)
        #expect(viewport == GraphViewport())
    }

    @Test func onlySomeSearchesCenterRightAway() {
        #expect(GraphSearch.Kind.allCases.filter(\.centersRightAway) == [.yIntercept, .intersection])
    }

    /// Centering brings other crossings into view, which must not replace the list.
    @Test func resultsStayUntilTheViewIsMoved() throws {
        let functions = functions("sin(x)", "0")
        var viewport = GraphViewport()
        var search = GraphSearch(kind: .intersection)
        let found = outcome(search, functions, viewport)
        let last = try #require(found.points.last)
        search.center(on: last, viewport: &viewport)
        #expect(viewport.center == CGPoint(x: last.x, y: last.y))
        #expect(outcome(search, functions, viewport) == found)
        #expect(outcome(GraphSearch(kind: .intersection), functions, viewport) != found)

        // Picking another result keeps the list as well.
        search.center(on: try #require(found.points.first), viewport: &viewport)
        #expect(outcome(search, functions, viewport) == found)

        let centered = viewport
        viewport.pan(by: CGSize(width: 1, height: 0))
        #expect(outcome(search, functions, viewport) != found)
        // Coming back to the same view, as with Reset View, is a new search.
        search.releaseResults(unlessShowing: viewport)
        #expect(outcome(search, functions, centered) != found)
    }

    @Test func aNewSearchLooksAtTheCurrentView() throws {
        let functions = functions("sin(x)", "0")
        var viewport = GraphViewport()
        var search = GraphSearch(kind: .intersection)
        let last = try #require(outcome(search, functions, viewport).points.last)
        search.center(on: last, viewport: &viewport)
        search.kind = .maximum
        #expect(outcome(search, functions, viewport)
            == outcome(GraphSearch(kind: .maximum), functions, viewport))
    }

    /// Max and Min always describe what is on screen, even right after centering on a result.
    @Test(arguments: [GraphSearch.Kind.maximum, .minimum])
    func extremaFollowTheView(kind: GraphSearch.Kind) throws {
        let functions = functions("x*sin(2x)")
        var viewport = GraphViewport()
        var search = GraphSearch(kind: kind)
        let found = outcome(search, functions, viewport)
        search.center(on: try #require(found.points.last), viewport: &viewport)
        #expect(outcome(search, functions, viewport) != found)
        #expect(outcome(search, functions, viewport)
            == outcome(GraphSearch(kind: kind), functions, viewport))
    }

    func outcome(
        _ search: GraphSearch, _ functions: [PlottedFunction], _ viewport: GraphViewport
    ) -> SearchOutcome {
        search.outcome(in: functions, viewport: viewport, size: size)
    }
}
