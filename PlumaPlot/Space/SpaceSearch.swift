//
//  SpaceSearch.swift
//  PlumaPlot
//

import Foundation

/// The searches on the 3D graph. The choices and results are those of the 2D graph, with one more
/// coordinate.
extension GraphSearch {
    private func searchedRegion(for region: SpaceRegion) -> SpaceRegion {
        if let heldRegion, heldRegion.shown == region { heldRegion.searched } else { region }
    }

    /// Moves the cube to a result, keeping the current results except for Max and Min.
    mutating func center(on point: SearchPoint, viewport: inout SpaceViewport) {
        let searched = searchedRegion(for: viewport.region)
        viewport.center(on: SpacePoint(point.x, point.y, point.z ?? 0))
        heldRegion = kind.isExtremum ? nil : (searched, viewport.region)
    }

    /// Moves the cube to the result closest to the origin, if there is any.
    mutating func centerOnResult(
        in functions: [PlottedFunction], viewport: inout SpaceViewport, scale: Double,
        meshes: [PlottedFunction.ID: SpaceMesh]
    ) {
        let outcome = outcome(in: functions, region: viewport.region, scale: scale, meshes: meshes)
        guard let index = outcome.indexClosestToOrigin else { return }
        center(on: outcome.points[index], viewport: &viewport)
        page = index / SearchOutcome.pointsPerPage
    }

    /// Goes back to searching the current view, unless centering is what led there.
    mutating func releaseResults(unlessShowing region: SpaceRegion) {
        if heldRegion?.shown != region { heldRegion = nil }
    }

    /// The typed ranges, to show them on the graph even before they are searched.
    func shownSpaceRange(in functions: [PlottedFunction]) -> SpaceRange? {
        guard isRangeSearch, case .space(.function(let function)) = selection(in: functions).first?.statement
        else { return nil }
        var ranges = SpaceRange()
        ranges[function.inputAxes.first] = try? range.parsed()
        ranges[function.inputAxes.second] = try? secondRange.parsed()
        return ranges.isEmpty ? nil : ranges
    }

    /// Looks for the max or min in the typed ranges.
    mutating func searchRange(in functions: [PlottedFunction], region: SpaceRegion, scale: Double) {
        guard isRangeSearch, let function = selection(in: functions).first,
              case .space(.function(let surface)) = function.statement
        else { return }
        page = 0
        rangeResult = (function, SearchOutcome { () throws(MathExpression.ParseError) in
            SpaceAnalyzer(region: region, scale: scale).extrema(
                kind.extremum, of: surface, in: (try range.parsed(), try secondRange.parsed())
            )
        })
    }

    /// - Parameters:
    ///   - scale: Screen points per math unit.
    ///   - meshes: Where surfaces meet is found on them.
    ///   - cache: The view asks again whenever it turns.
    func outcome(
        in functions: [PlottedFunction], region: SpaceRegion, scale: Double,
        meshes: [PlottedFunction.ID: SpaceMesh], cache: SpaceSearchCache = SpaceSearchCache()
    ) -> SearchOutcome {
        let (first, second) = selection(in: functions)
        guard let first else { return missingFunction("a function", in: functions) }
        guard let statement = first.spaceStatement else { return .brokenFunction }
        if kind.isExtremum {
            switch statement {
            case .function: break
            case .equation: return .onlyFunctionsHaveExtrema
            default: return .onlyValueInSpace
            }
            if usesRange { return rangeOutcome(in: functions) ?? SearchOutcome() }
        }

        var key = SpaceSearchCache.Key(
            kind: kind, first: statement, region: searchedRegion(for: region), scale: scale
        )
        switch kind {
        case .value:
            let texts = [inputText, secondInputText].prefix(first.inputNames.count)
            guard !texts.contains(where: \.isBlank) else { return SearchOutcome() }
            return SearchOutcome { () throws(MathExpression.ParseError) in
                for text in texts { key.inputs.append(try MathExpression.constant(parsing: text)) }
                return cache.outcome(for: key)
            }
        case .intersection:
            guard let second else { return missingFunction("a second function", in: functions) }
            guard let other = second.spaceStatement else { return .brokenFunction }
            key.second = other
            key.meshes = [meshes[first.id], meshes[second.id]]
        case .maximum, .minimum, .yIntercept:
            break
        }
        return cache.outcome(for: key)
    }
}

/// Remembers the last search on the 3D graph.
final class SpaceSearchCache {
    struct Key: Equatable {
        let kind: GraphSearch.Kind
        let first: SpaceStatement
        var second: SpaceStatement?
        var inputs: [Double] = []
        let region: SpaceRegion
        let scale: Double
        /// Of both functions, for intersections.
        var meshes: [SpaceMesh?] = []

        fileprivate func search() -> SearchOutcome {
            let analyzer = SpaceAnalyzer(region: region, scale: scale)
            switch kind {
            case .value: return analyzer.value(of: first, at: inputs)
            case .yIntercept: return analyzer.zIntercepts(of: first)
            case .intersection:
                guard let second else { return SearchOutcome() }
                return analyzer.intersections(of: first, and: second, meshes: (meshes[0], meshes[1]))
            case .maximum, .minimum:
                guard case .function(let function) = first else { return .onlyValueInSpace }
                return analyzer.extrema(kind.extremum, of: function)
            }
        }
    }

    private var last: (key: Key, outcome: SearchOutcome)?

    func outcome(for key: Key) -> SearchOutcome {
        if let last, last.key == key { return last.outcome }
        let outcome = key.search()
        last = (key, outcome)
        return outcome
    }
}
