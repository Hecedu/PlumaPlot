//
//  SpaceView.swift
//  PlumaPlot
//

import SwiftUI

/// The 3D graph with its search panel.
struct SpaceView: View {
    @Binding var explorer: SpaceExplorer
    let meshes: SpaceMeshUpdater
    /// How far the view cube is from the bottom, where the window can have buttons.
    var cubeInset = 12.0
    /// Called with where the graph is, and how much of it the sidebar covers.
    let onAreaChange: (GraphArea) -> Void
    let onAddFunction: () -> Void

    /// The result under the pointer in the search panel.
    @State private var hoveredPoint: SearchPoint?
    /// The result last centered on by clicking it.
    @State private var selectedPoint: SearchPoint?
    @State private var cache = SpaceSearchCache()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let area = explorer.area, search = explorer.search, scale = explorer.scale
        let functions = explorer.functions
        let outcome = explorer.isSearchPresented && area.size != .zero
            ? search.outcome(
                in: functions, region: explorer.viewport.region, scale: scale, meshes: meshes.results,
                cache: cache
            )
            : SearchOutcome()
        // Half a point on screen, to find it again after moving.
        let selectedPoint = outcome.point(near: selectedPoint, within: 0.5 / scale)
        let highlightedPoint = outcome.point(near: hoveredPoint, within: 0.5 / scale) ?? selectedPoint
        let format = { CurveAnalyzer.formatted($0, scale: scale) }

        SpaceGraphView(
            functions: functions,
            markers: outcome.markers(highlighting: highlightedPoint, format: format),
            markerColor: search.markerColor(in: functions),
            range: explorer.isSearchPresented ? search.shownSpaceRange(in: functions) : nil,
            highlights: outcome.lines,
            viewport: $explorer.viewport,
            coveredWidth: area.coveredWidth,
            isGridShown: explorer.isGridShown,
            isSurfaceGridShown: explorer.isSurfaceGridShown,
            tracesSurfaces: explorer.tracesSurfaces,
            meshes: meshes
        )
        .extendedGraph(onAreaChange: onAreaChange)
        // Behind the search panel, which can reach it in a small window.
        .overlay(alignment: .bottomTrailing) {
            ViewCube(
                viewport: explorer.viewport,
                onChoose: { explorer.look(from: $0, glides: !reduceMotion) },
                onTurn: { explorer.viewport.turn(by: $0) }
            )
            .padding(.trailing, 8)
            .padding(.bottom, cubeInset)
        }
        .background {
            if explorer.isGliding {
                // After the app was busy, even less than the clock allows, as a glide only takes a moment.
                FrameClock { explorer.advanceGlide(by: min($0, 0.05)) }
            }
        }
        .overlay(alignment: .topLeading) {
            if explorer.isSearchPresented {
                SearchPanel(
                    search: $explorer.search, dimensions: .three, functions: functions, outcome: outcome,
                    format: format, hoveredPoint: $hoveredPoint, selectedPoint: selectedPoint,
                    onSelect: { point in
                        explorer.center(on: point)
                        self.selectedPoint = point
                    },
                    onSubmit: centerOnResult,
                    onSearchRange: {
                        explorer.search.searchRange(
                            in: functions, region: explorer.viewport.region, scale: scale
                        )
                    },
                    onAddFunction: onAddFunction,
                    onClose: { explorer.isSearchPresented = false }
                )
            }
        }
        .focusedSceneValue(\.spaceCommandTarget, SpaceCommandTarget(
            direction: explorer.viewport.direction, isOrthographic: explorer.viewport.isOrthographic,
            isSurfaceGridShown: explorer.isSurfaceGridShown, hasWalls: explorer.viewport.hasWalls,
            tracesSurfaces: explorer.tracesSurfaces, change: { $0(&explorer) }
        ))
        .onChange(
            of: [search.kind, search.firstID, search.secondID, explorer.isSearchPresented] as [AnyHashable],
            startSearch
        )
        .onChange(of: explorer.viewport.region) {
            explorer.search.releaseResults(unlessShowing: explorer.viewport.region)
        }
        // Also when a change in another mode is undone, which leads here.
        .onChange(of: functions.map(\.content), initial: true) {
            explorer.functions.updateSliderValues()
            explorer.search.heldRegion = nil
        }
    }

    private func startSearch() {
        hoveredPoint = nil
        selectedPoint = nil
        if explorer.search.kind.centersRightAway { centerOnResult() }
    }

    private func centerOnResult() { explorer.centerOnResult(meshes: meshes.results) }
}

/// Chooses how the 3D graph is drawn.
struct ViewOptionsButton: View {
    @Binding var isOrthographic: Bool
    @Binding var isSurfaceGridShown: Bool
    @Binding var hasWalls: Bool
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        PopUpMenuButton(items: [
            PopUpMenuItem(
                title: AppCommand.toggleOrthographic.title, systemImage: "cube.transparent", isOn: isOrthographic
            ) { isOrthographic.toggle() },
            PopUpMenuItem(
                title: AppCommand.toggleSurfaceGrid.title, systemImage: "squareshape.split.3x3",
                isOn: isSurfaceGridShown
            ) { isSurfaceGridShown.toggle() },
            PopUpMenuItem(title: AppCommand.toggleWalls.title, systemImage: "stairs", isOn: hasWalls) {
                hasWalls.toggle()
            },
        ]) {
            GlassButtonLabel(title: "View Options", systemImage: "slider.horizontal.3")
                .frame(width: 32, height: 32)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(appearsActive ? .primary : .tertiary)
        .glassEffect(.regular.interactive(), in: .circle)
        .help("Choose how the graph is drawn")
    }
}
