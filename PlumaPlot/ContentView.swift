//
//  ContentView.swift
//  PlumaPlot
//
//  Created by Hector Magana on 4/6/26.
//

import SwiftUI

struct ContentView: View {
    @State var mode = AppMode.graph
    @State private var explorer = FractalExplorer()
    @State private var functions = [PlottedFunction(colorIndex: 0)]
    @State private var viewport = GraphViewport()
    @State private var isSidebarPresented = true
    @State private var search = GraphSearch()
    @State private var isSearchPresented = false
    /// The size of the graph, or of the large fractal in its place.
    @State private var graphSize = CGSize.zero
    /// The result under the pointer in the search panel.
    @State private var hoveredPoint: SearchPoint?
    /// The result last centered on by clicking it.
    @State private var selectedPoint: SearchPoint?
    @State private var editRequest: PlottedFunction.ID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch mode {
            case .graph: graph
            case .fractal:
                FractalView(explorer: $explorer) { graphSize = $0 }
                    .overlay(alignment: .bottomLeading) { bottomControls.padding(12) }
            }
        }
        .frame(minWidth: 360, minHeight: 320)
        .inspector(isPresented: $isSidebarPresented) {
            sidebar.inspectorColumnWidth(min: 240, ideal: 300, max: 480)
        }
        .focusedSceneValue(\.appMode, $mode)
    }

    private var bottomControls: some View {
        HStack(spacing: 8) {
            switch mode {
            case .graph:
                ZoomControls(onZoom: { viewport.zoom(by: $0) }, onHome: { viewport = GraphViewport() })
            case .fractal:
                ZoomControls(
                    onZoom: { factor in
                        let middle = CGPoint(x: graphSize.width / 2, y: graphSize.height / 2)
                        explorer.zoom(by: factor, around: middle, in: graphSize, glides: !reduceMotion)
                    },
                    onHome: { explorer.goHome(in: graphSize) }, homeHelp: "Show the whole set"
                )
            }
            ModeSwitch(mode: $mode)
            Spacer(minLength: 0)
            // They are in the sidebar otherwise.
            if !isSidebarPresented {
                switch mode {
                case .graph: panelButtons
                case .fractal: fractalSidebarButton
                }
            }
        }
    }

    private var sidebar: some View {
        ZStack {
            // Only hidden in the other mode, so that it stays as it was left.
            FunctionSidebar(
                functions: $functions, editRequest: $editRequest, note: note(for:),
                onShowPoints: { viewport.show($0, in: graphSize) },
                onReveal: {
                    mode = .graph
                    isSidebarPresented = true
                }
            ) {
                panelButtons
            }
            .opacity(mode == .graph ? 1 : 0)
            .disabled(mode != .graph)
            .accessibilityHidden(mode != .graph)

            if mode == .fractal {
                FractalSidebar(explorer: $explorer, size: graphSize) { fractalSidebarButton }
            }
        }
    }

    private var fractalSidebarButton: some View {
        SidebarButton(title: "Settings", isSidebarPresented: $isSidebarPresented)
    }

    @ViewBuilder private var graph: some View {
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
            .overlay(alignment: .bottomLeading) { bottomControls.padding(12) }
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
    }

    private var panelButtons: some View {
        PanelButtons(isSearchPresented: $isSearchPresented, isSidebarPresented: $isSidebarPresented)
    }

    /// Explains why an equation or inequality isn't on the graph.
    private func note(for function: PlottedFunction) -> String? {
        // The hidden sidebar would ask for it whenever the pointer moves over a fractal.
        guard mode == .graph, graphSize != .zero else { return nil }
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
