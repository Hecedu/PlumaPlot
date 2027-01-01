//
//  WindowContent.swift
//  PlumaPlot
//

import Foundation

/// What a file keeps of a window: all of its modes, and which one is shown. See `WindowFile` for how it is
/// written.
nonisolated struct WindowContent: Equatable, Sendable {
    /// A row of the sidebar.
    struct Row: Equatable, Sendable {
        var typing = PlottedFunction.Typing()
        var style = CurveStyle(colorIndex: 0, thickness: 2, lineStyle: .solid)
        var isVisible = true
    }

    var mode = AppMode.graph

    var graphRows = [Row()]
    var graphViewport = GraphViewport()
    var isGraphGridShown = true

    var spaceRows = [Row()]
    var spaceViewport = SpaceViewport()
    var isSpaceGridShown = true
    var isSurfaceGridShown = false

    var fractal = FractalExplorer.Content()

    /// Whether only the views differ, rather than anything that was typed or chosen for a row.
    func hasSameWork(as other: Self) -> Bool {
        graphRows == other.graphRows && spaceRows == other.spaceRows
    }
}

extension WindowContent.Row {
    init(_ function: PlottedFunction) {
        self.init(typing: function.typing, style: function.style, isVisible: function.isVisible)
    }
}

extension [PlottedFunction] {
    init(_ rows: [WindowContent.Row], for dimensions: GraphDimensions) {
        self = rows.map { row in
            var function = PlottedFunction(colorIndex: 0, dimensions: dimensions)
            function.style = row.style
            function.isVisible = row.isVisible
            function.typing = row.typing
            return function
        }
        updateSliderValues()
    }
}
