//
//  ContentView.swift
//  PlumaPlot
//
//  Created by Hector Magana on 4/6/26.
//

import SwiftUI

struct ContentView: View {
    /// The file of the window. Missing in tests and previews.
    private let document: GraphDocument?
    /// Missing until it is saved.
    private let fileName: String?
    @State private var mode: AppMode
    @State private var explorer: FractalExplorer
    @State private var space: SpaceExplorer
    @State private var spaceMeshes = SpaceMeshUpdater()
    /// Its sidebar is only there once it is needed.
    @State private var wasSpaceShown = false
    @State private var functions: [PlottedFunction]
    @State private var viewport: GraphViewport
    @State private var isSidebarPresented: Bool
    /// Of the graph. The explorer has that of fractals.
    @State private var isGridShown: Bool
    @State private var contours = ContourUpdater()
    @State private var search = GraphSearch()
    @State private var isSearchPresented = false
    /// Where the graph is, or the large fractal in its place.
    @State private var area = GraphArea()
    /// The result under the pointer in the search panel.
    @State private var hoveredPoint: SearchPoint?
    /// The result last centered on by clicking it.
    @State private var selectedPoint: SearchPoint?
    @State private var editRequest: PlottedFunction.ID?
    /// For a sidebar that isn't there yet.
    @State private var sidebarCommand: SidebarCommand?
    // Both are shared with the other windows.
    private let paletteLibrary = PaletteLibrary.shared
    private let fractalLibrary = FractalLibrary.shared
    @State private var windowReference = WindowReference()
    @State private var exporter = WindowExporter()
    @State private var windowTabs = WindowTabs()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter mode: Instead of the one in the file.
    init(mode: AppMode? = nil, document: GraphDocument? = nil, fileName: String? = nil) {
        self.document = document
        self.fileName = fileName
        let content = document?.opened ?? WindowContent()
        _mode = State(initialValue: mode ?? content.mode)
        _functions = State(initialValue: [PlottedFunction](content.graphRows, for: .two))
        _viewport = State(initialValue: content.graphViewport)
        _isSidebarPresented = State(initialValue: UserDefaults.app.value(of: AppSettings.showsSidebar))
        _isGridShown = State(initialValue: content.isGraphGridShown)
        _space = State(initialValue: SpaceExplorer(content))
        _explorer = State(initialValue: FractalExplorer(
            content.fractal, formulas: FractalLibrary.shared.fractalFormulas, palettes: PaletteLibrary.shared.all
        ))
    }

    /// What the file keeps.
    private var content: WindowContent {
        WindowContent(
            mode: mode, graphRows: functions.map { WindowContent.Row($0) },
            graphViewport: viewport,
            isGraphGridShown: isGridShown, spaceRows: space.functions.map { WindowContent.Row($0) },
            spaceViewport: space.viewport, isSpaceGridShown: space.isGridShown,
            isSurfaceGridShown: space.isSurfaceGridShown, fractal: explorer.content
        )
    }

    // MARK: Exporting

    /// Not while there is nothing to export or an export goes on.
    private var canExport: Bool { !exporter.isBusy && !area.visibleFrame.isEmpty }

    private func export() {
        guard canExport else { return }
        exporter.export(
            exportScene, name: fileName ?? mode.exportName, isDark: colorScheme == .dark, in: windowReference.window
        )
    }

    /// The part in view.
    private var exportScene: ExportScene {
        let content: ExportScene.Content = switch mode {
        case .graph: .graph(functions: functions, viewport: viewport)
        case .space:
            .space(
                functions: space.functions, viewport: space.viewport,
                isSurfaceGridShown: space.isSurfaceGridShown
            )
        case .fractal:
            .fractal(
                set: explorer.largeSet, viewport: explorer.viewport(in: area.visibleSize),
                detail: explorer.detail, palette: explorer.palette
            )
        }
        return ExportScene(content: content, size: area.visibleSize, isGridShown: gridBinding.wrappedValue)
    }

    // MARK: Layout

    /// Next to the window's buttons, as there is no title bar to show it. Tabs already have it.
    @ViewBuilder private var nameLabel: some View {
        if let fileName, !windowTabs.isBarShown {
            GeometryReader { geometry in
                let height = geometry.safeAreaInsets.top, start = 76.0
                // In full screen, the title comes with the menu bar.
                if height > 0 {
                    Text(fileName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        // Fractals have any color.
                        .background(.regularMaterial.opacity(mode == .fractal ? 1 : 0), in: .capsule)
                        .accessibilityLabel("File \(fileName)")
                        .frame(maxWidth: max(0, geometry.size.width - start - 12), alignment: .leading)
                        .frame(height: height)
                        .padding(.leading, start)
                        .offset(y: -height)
                }
            }
            .allowsHitTesting(false)
        }
    }

    var body: some View {
        Group {
            switch mode {
            case .graph: graph
            case .space:
                SpaceView(
                    explorer: $space, meshes: spaceMeshes, cubeInset: cubeInset, onAreaChange: update,
                    onAddFunction: addFunction
                )
                .overlay(alignment: .bottomLeading) { bottomControls.padding(12) }
            case .fractal:
                FractalView(explorer: $explorer, onAreaChange: update)
                    .overlay(alignment: .bottomLeading) { bottomControls.padding(12) }
            }
        }
        .frame(minWidth: 360, minHeight: 320)
        .overlay(alignment: .topLeading) { ModeSwitch(mode: $mode).padding(12) }
        .overlay(alignment: .topLeading) { nameLabel }
        .modifier(ExportProgress(exporter: exporter))
        // The picture goes on behind it, and all controls on top of the picture move down.
        .safeAreaInset(edge: .top, spacing: 0) {
            if windowTabs.isBarShown { WindowTabBar(tabs: windowTabs) }
        }
        // The system's bar would make it larger, before it is on screen.
        .onGeometryChange(for: Double.self) { $0.safeAreaInsets.top } action: { _ in windowTabs.refresh() }
        .inspector(isPresented: $isSidebarPresented) {
            sidebar.inspectorColumnWidth(min: 240, ideal: 300, max: 480)
        }
        .focusedSceneValue(\.windowCommandTarget, commandTarget)
        .focusedSceneValue(\.fractalCommandTarget, mode == .fractal ? fractalCommandTarget : nil)
        .background {
            WindowReader(reference: windowReference) { [windowTabs] in windowTabs.follow($0) }
        }
        .onChange(of: content) { _, content in document?.update(to: content, in: windowReference.window) }
        .onChange(of: mode, initial: true) { if mode == .space { wasSpaceShown = true } }
        // The field that was typed in is only hidden, and would go on taking keys.
        .onChange(of: mode) { windowReference.window?.makeFirstResponder(nil) }
        // Another window can change or delete the palette that is used here.
        .onChange(of: paletteLibrary.all) { old, new in explorer.updatePalette(from: old, to: new) }
        // Or the formula.
        .onChange(of: fractalLibrary.formulas) {
            explorer.updateFormulas(from: fractalLibrary.fractalFormulas)
        }
    }

    /// Comes at each step of the sidebar's own animation. The picture moves along, in the middle of the rest.
    private func update(_ area: GraphArea) {
        self.area = area
        space.area = area
    }

    /// That of all of the graph, with the covered part.
    private var wholeViewport: Binding<GraphViewport> {
        let coveredWidth = area.coveredWidth
        return Binding { viewport.widened(by: coveredWidth) } set: {
            viewport = $0.widened(by: -coveredWidth)
        }
    }

    /// The view cube goes above the buttons on the right, or those on the left if it would touch them.
    private var cubeInset: Double {
        isSidebarPresented && area.visibleSize.width > 400 ? 8 : 12 + 32 + 4
    }

    /// Centers what is shown, at its first size.
    private func resetView() {
        switch mode {
        case .graph: viewport = GraphViewport()
        case .space: space.goHome()
        case .fractal: explorer.goHome(in: area.visibleSize)
        }
    }

    /// By a step, around the middle of the part in view.
    private func zoom(by factor: Double) {
        switch mode {
        case .graph: viewport.zoom(by: factor)
        case .space: space.viewport.zoom(by: factor)
        case .fractal:
            explorer.zoom(
                by: factor, around: area.visibleFrame.center, in: area.visibleSize, glides: !reduceMotion
            )
        }
    }

    // MARK: Menu bar

    private var gridBinding: Binding<Bool> {
        switch mode {
        case .graph: $isGridShown
        case .space: $space.isGridShown
        case .fractal: $explorer.isGridShown
        }
    }

    /// Fractals have none, and leave that of the graph as it is.
    private var searchBinding: Binding<GraphSearch> { mode == .space ? $space.search : $search }

    private var isSearchPresentedBinding: Binding<Bool> {
        mode == .space ? $space.isSearchPresented : $isSearchPresented
    }

    private var commandTarget: WindowCommandTarget {
        let isSearching = mode != .fractal && isSearchPresentedBinding.wrappedValue
        return WindowCommandTarget(
            window: ObjectIdentifier(windowReference), mode: mode, isGridShown: gridBinding.wrappedValue,
            isSidebarPresented: isSidebarPresented,
            searchKind: isSearching ? searchBinding.wrappedValue.kind : nil, canExport: canExport,
            perform: perform
        )
    }

    private func perform(_ command: WindowCommandTarget.Command) {
        switch command {
        case .newTab: windowTabs.add()
        case .export: export()
        case .show(let newMode): mode = newMode
        case .zoom(by: let factor): zoom(by: factor)
        case .resetView: resetView()
        case .toggleGrid: gridBinding.wrappedValue.toggle()
        case .toggleSidebar: isSidebarPresented.toggle()
        case .toggleSearch: isSearchPresentedBinding.wrappedValue.toggle()
        case .find(let kind):
            searchBinding.wrappedValue.kind = kind
            isSearchPresentedBinding.wrappedValue = true
        case .add(let command):
            isSidebarPresented = true
            sidebarCommand = command
        }
    }

    private var fractalLibraryActions: FractalLibraryActions {
        FractalLibraryActions(
            library: fractalLibrary, explorer: $explorer, largePictureSize: area.visibleSize,
            undoManager: { windowReference.undoManager }, onReveal: { revealSidebar(for: .fractal) }
        )
    }

    private func revealSidebar(for newMode: AppMode) {
        mode = newMode
        isSidebarPresented = true
    }

    private var fractalCommandTarget: FractalCommandTarget {
        let actions = fractalLibraryActions
        return FractalCommandTarget(
            window: ObjectIdentifier(windowReference), smallSetName: explorer.smallSetName,
            isSmallPictureHidden: explorer.isThumbnailHidden, corner: explorer.thumbnailCorner,
            canSavePlace: actions.canSaveShownPlace, canSaveJuliaSet: actions.canSaveJuliaSet,
            canEditFormula: fractalLibrary.savedFormula(explorer.formula.id) != nil,
            canEditPalette: paletteLibrary.custom.contains { $0.id == explorer.palette.id }, perform: perform
        )
    }

    private func perform(_ command: FractalCommandTarget.Command) {
        let paletteActions = PaletteActions(
            library: paletteLibrary, explorer: $explorer, undoManager: { windowReference.undoManager },
            onReveal: { revealSidebar(for: .fractal) }
        )
        switch command {
        case .swapSets, .toggleSmallPicture, .moveSmallPicture, .rotate: break
        // The others lead to something in the sidebar.
        default: isSidebarPresented = true
        }
        switch command {
        case .swapSets: explorer.swap()
        case .toggleSmallPicture:
            withAnimation(reduceMotion ? nil : .snappy) { explorer.isThumbnailHidden.toggle() }
        case .moveSmallPicture(let corner):
            withAnimation(reduceMotion ? nil : .snappy) { explorer.thumbnailCorner = corner }
        case .rotate(let turn): explorer.rotate(turn, in: area, glides: !reduceMotion)
        case .savePlace: fractalLibraryActions.saveShownPlace()
        case .saveJuliaSet: fractalLibraryActions.saveShownJuliaSet()
        case .newFormula: fractalLibraryActions.addFormula()
        case .editFormula: if let id = explorer.formula.saved?.id { fractalLibraryActions.edit(id) }
        case .newPalette: paletteActions.add()
        case .editPalette: paletteActions.edit(explorer.palette)
        }
    }

    // MARK: Controls

    private var bottomControls: some View {
        HStack(spacing: 8) {
            ZoomControls(
                onZoom: zoom, onHome: resetView,
                homeHelp: mode == .fractal ? "Show the whole set" : "Center on the origin"
            )
            GridButton(isGridShown: gridBinding)
            if mode == .space {
                ViewOptionsButton(
                    isOrthographic: $space.viewport.isOrthographic,
                    isSurfaceGridShown: $space.isSurfaceGridShown, hasWalls: $space.viewport.hasWalls
                )
                TraceButton(tracesSurfaces: $space.tracesSurfaces)
            }
            Spacer(minLength: 0)
            // They are in the sidebar otherwise.
            if !isSidebarPresented {
                switch mode {
                case .graph, .space: panelButtons
                case .fractal: fractalSidebarButton
                }
            }
        }
    }

    private var sidebar: some View {
        ZStack {
            // Only hidden in the other modes, so that they stay as they were left.
            FunctionSidebar(
                functions: $functions, editRequest: $editRequest, note: note(for:),
                onShowPoints: { viewport.show($0.points, in: area.visibleSize) },
                onReveal: { revealSidebar(for: .graph) },
                commandRequest: mode == .graph ? $sidebarCommand : .constant(nil)
            ) {
                if mode == .graph { panelButtons }
            }
            .modifier(Shown(isShown: mode == .graph))

            if mode == .space || wasSpaceShown {
                FunctionSidebar(
                    functions: $space.functions, dimensions: .three, editRequest: $space.editRequest,
                    note: note(for:), onShowPoints: { space.viewport.show($0.spacePoints) },
                    onReveal: { revealSidebar(for: .space) },
                    commandRequest: mode == .space ? $sidebarCommand : .constant(nil)
                ) {
                    if mode == .space { panelButtons }
                }
                .environment(\.isSurfaceGridShown, space.isSurfaceGridShown)
                .modifier(Shown(isShown: mode == .space))
            }

            if mode == .fractal {
                FractalSidebar(
                    explorer: $explorer, largePictureSize: area.visibleSize,
                    onReveal: { revealSidebar(for: .fractal) }
                ) {
                    fractalSidebarButton
                }
            }
        }
        // Text would be hard to read over a bright fractal, or over a dark one in light mode.
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.65))
    }

    private var fractalSidebarButton: some View {
        SidebarButton(title: "Settings", isSidebarPresented: $isSidebarPresented)
    }

    @ViewBuilder private var graph: some View {
        let analyzer = CurveAnalyzer(viewport: viewport, size: area.visibleSize)
        let outcome = isSearchPresented && area.size != .zero
            ? search.outcome(in: functions, viewport: viewport, size: area.visibleSize)
            : SearchOutcome()

        // Half a point on screen, to find it again after panning.
        let selectedPoint = outcome.point(near: selectedPoint, within: 0.5 / viewport.scale)
        let highlightedPoint = outcome.point(near: hoveredPoint, within: 0.5 / viewport.scale)
            ?? selectedPoint

        GraphView(
            functions: functions,
            markers: outcome.markers(highlighting: highlightedPoint, format: analyzer.formatted),
            markerColor: search.markerColor(in: functions),
            range: isSearchPresented ? search.shownRange(in: functions) : nil,
            viewport: wholeViewport,
            coveredWidth: area.coveredWidth,
            isGridShown: isGridShown,
            contours: contours
        )
            .extendedGraph(onAreaChange: update)
            .overlay(alignment: .bottomLeading) { bottomControls.padding(12) }
            .overlay(alignment: .topLeading) {
                if isSearchPresented {
                    SearchPanel(
                        search: $search, functions: functions, outcome: outcome,
                        format: analyzer.formatted, hoveredPoint: $hoveredPoint,
                        selectedPoint: selectedPoint,
                        onSelect: { point in
                            search.center(on: point, viewport: &viewport, size: area.visibleSize)
                            self.selectedPoint = point
                        },
                        onSubmit: centerOnResult,
                        onSearchRange: {
                            search.searchRange(in: functions, viewport: viewport, size: area.visibleSize)
                        },
                        onAddFunction: addFunction,
                        onClose: { isSearchPresented = false }
                    )
                }
            }
            .onChange(
                of: [search.kind, search.firstID, search.secondID, isSearchPresented] as [AnyHashable],
                startSearch
            )
            .onChange(of: viewport) { search.releaseResults(unlessShowing: viewport) }
            .onChange(of: functions.map(\.content)) {
                functions.updateSliderValues()
                search.releaseResults()
            }
    }

    private var panelButtons: some View {
        PanelButtons(isSearchPresented: isSearchPresentedBinding, isSidebarPresented: $isSidebarPresented)
    }

    /// Explains why an equation or inequality isn't on the graph.
    private func note(for function: PlottedFunction) -> String? {
        // The hidden sidebar would ask for it whenever the pointer moves over a fractal.
        guard mode == (function.dimensions == .three ? .space : .graph), area.size != .zero
        else { return nil }
        let isMissing = switch function.statement {
        case .equation(let equation):
            EquationSolver(viewport: viewport, size: area.visibleSize).solutions(of: equation).isEmpty
        case .relation, .inequality:
            // Those that are drawn, as finding them for another part takes time. While the view
            // changes, the note is still the one for the last contour or mesh.
            contours.found[function.id]?.result.isEmpty(in: area.visibleFrame) ?? false
        case .space(.equation), .space(.inequality):
            spaceMeshes.found[function.id]?.result.isEmpty ?? false
        case .function, .polar, .parametric, .points, .slider, .space, nil:
            false
        }
        return isMissing ? "No solution in view" : nil
    }

    /// Edits an empty function if there is one, or else a new one.
    private func addFunction() {
        isSidebarPresented = true
        if mode == .space {
            space.editRequest = space.functions.showBlank(for: .three)
        } else {
            editRequest = functions.showBlank()
        }
    }

    private func startSearch() {
        hoveredPoint = nil
        selectedPoint = nil
        if search.kind.centersRightAway { centerOnResult() }
    }

    private func centerOnResult() {
        guard isSearchPresented, area.size != .zero else { return }
        search.centerOnResult(in: functions, viewport: &viewport, size: area.visibleSize)
    }
}

/// Keeps what isn't shown, but out of the way.
private struct Shown: ViewModifier {
    let isShown: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .disabled(!isShown)
            .accessibilityHidden(!isShown)
    }
}

#Preview {
    ContentView()
}
