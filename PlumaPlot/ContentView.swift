//
//  ContentView.swift
//  PlumaPlot
//
//  Created by Hector Magana on 4/6/26.
//

import SwiftUI

struct ContentView: View {
    @State private var functions = [PlottedFunction(colorIndex: 0)]
    @State private var viewport = GraphViewport()
    @State private var isSidebarPresented = true
    @State private var search = GraphSearch()
    @State private var isSearchPresented = false
    @State private var graphSize = CGSize.zero
    /// The result under the pointer in the search panel.
    @State private var hoveredPoint: SearchPoint?
    /// The result last centered on by clicking it.
    @State private var selectedPoint: SearchPoint?
    @State private var editRequest: PlottedFunction.ID?

    var body: some View {
        let analyzer = CurveAnalyzer(viewport: viewport, size: graphSize)
        let outcome = isSearchPresented && graphSize != .zero
            ? search.outcome(in: functions, viewport: viewport, size: graphSize)
            : SearchOutcome()

        // Half a point on screen, to find it again after panning.
        let selectedPoint = outcome.point(near: selectedPoint, within: 0.5 / viewport.scale)
        let highlightedPoint = outcome.point(near: hoveredPoint, within: 0.5 / viewport.scale)
            ?? selectedPoint

        GraphView(
            functions: functions,
            markers: outcome.points.map { point in
                GraphMarker(x: point.x, y: point.y, isHighlighted: point == highlightedPoint) {
                    "(\(analyzer.formatted(point.x)), \(analyzer.formatted(point.y)))"
                }
            },
            markerColor: search.kind == .intersection
                ? .primary
                : search.selection(in: functions).first?.color ?? .primary,
            range: isSearchPresented ? search.shownRange(in: functions) : nil,
            viewport: $viewport
        )
            .onGeometryChange(for: CGSize.self, of: \.size) { graphSize = $0 }
            // Behind the window's buttons. Everything on top of the graph stays clear of them.
            .ignoresSafeArea(edges: .top)
            .frame(minWidth: 360, minHeight: 320)
            .overlay(alignment: .bottomLeading) {
                ZoomControls(viewport: $viewport)
                    .padding(12)
            }
            .overlay(alignment: .bottomTrailing) {
                // They are in the sidebar otherwise.
                if !isSidebarPresented { panelButtons.padding(12) }
            }
            .overlay(alignment: .topLeading) {
                if isSearchPresented {
                    SearchPanel(
                        search: $search, functions: functions, outcome: outcome,
                        format: analyzer.formatted, hoveredPoint: $hoveredPoint,
                        selectedPoint: selectedPoint,
                        onSelect: { point in
                            search.center(on: point, viewport: &viewport)
                            self.selectedPoint = point
                        },
                        onSubmit: centerOnResult,
                        onSearchRange: {
                            search.searchRange(in: functions, viewport: viewport, size: graphSize)
                        },
                        onAddFunction: addFunction,
                        onClose: { isSearchPresented = false }
                    )
                    .padding(12)
                }
            }
            .onChange(of: search.kind, startSearch)
            .onChange(of: search.firstID, startSearch)
            .onChange(of: search.secondID, startSearch)
            .onChange(of: isSearchPresented, startSearch)
            .onChange(of: viewport) { search.releaseResults(unlessShowing: viewport) }
            .onChange(of: functions.map(\.content)) {
                functions.updateParameters()
                search.releaseResults()
            }
            .inspector(isPresented: $isSidebarPresented) {
                FunctionSidebar(
                    functions: $functions, editRequest: $editRequest, note: note(for:),
                    onShowPoints: { viewport.show($0, in: graphSize) }
                ) {
                    panelButtons
                }
                    .inspectorColumnWidth(min: 240, ideal: 300, max: 480)
            }
    }

    private var panelButtons: some View {
        PanelButtons(isSearchPresented: $isSearchPresented, isSidebarPresented: $isSidebarPresented)
    }

    /// Explains why an equation or inequality isn't on the graph.
    private func note(for function: PlottedFunction) -> String? {
        guard graphSize != .zero else { return nil }
        let isMissing = switch function.statement {
        case .equation(let equation):
            EquationSolver(viewport: viewport, size: graphSize).solutions(of: equation).isEmpty
        case .relation(let relation):
            ContourCache.shared.contour(of: relation, viewport: viewport, size: graphSize).isEmpty
        case .inequality(let inequality):
            ContourCache.shared.contour(of: inequality, viewport: viewport, size: graphSize).isEmpty
        case .function, .polar, .parametric, .points, .slider, nil:
            false
        }
        return isMissing ? "No solution in view" : nil
    }

    /// Edits an empty function if there is one, or else a new one.
    private func addFunction() {
        if !functions.contains(where: \.isBlank) { functions.append(.next(after: functions)) }
        guard let index = functions.firstIndex(where: \.isBlank) else { return }
        functions[index].isVisible = true
        isSidebarPresented = true
        editRequest = functions[index].id
    }

    private func startSearch() {
        hoveredPoint = nil
        selectedPoint = nil
        if search.kind.centersRightAway { centerOnResult() }
    }

    private func centerOnResult() {
        guard isSearchPresented, graphSize != .zero else { return }
        search.centerOnResult(in: functions, viewport: &viewport, size: graphSize)
    }
}

#Preview {
    ContentView()
}
