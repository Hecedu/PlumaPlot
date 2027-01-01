//
//  SpaceExplorer.swift
//  PlumaPlot
//

import SwiftUI

/// The 3D graph of a window: its functions, and how it is looked at.
struct SpaceExplorer {
    var functions = [PlottedFunction(colorIndex: 0, dimensions: .three)]
    var viewport = SpaceViewport()
    var isGridShown = true
    /// Lines at round numbers on the surfaces, which are plain otherwise.
    var isSurfaceGridShown = false
    /// Whether dragging a surface traces it, rather than turning the view.
    var tracesSurfaces = false
    var search = GraphSearch()
    var isSearchPresented = false
    var editRequest: PlottedFunction.ID?

    /// The cube is in the middle of the part in view, and moves along when the sidebar slides over the graph.
    var area = GraphArea()

    /// Screen points per math unit.
    var scale: Double {
        SpaceProjection(viewport: viewport, size: area.visibleSize).mathScale
    }

    /// Where it was at first. How it is drawn stays.
    mutating func goHome() {
        let old = viewport
        viewport = SpaceViewport()
        viewport.isOrthographic = old.isOrthographic
        viewport.hasWalls = old.hasWalls
    }

    init() {}

    /// As it was left in a file.
    init(_ content: WindowContent) {
        functions = [PlottedFunction](content.spaceRows, for: .three)
        viewport = content.spaceViewport
        isGridShown = content.isSpaceGridShown
        isSurfaceGridShown = content.isSurfaceGridShown
    }

    // MARK: Turning to a direction

    private struct Glide {
        let start: SpaceDirection
        let goal: SpaceDirection
        /// Where it left the view, which someone else can turn as well.
        var current: SpaceDirection
        /// From 0 to 1.
        var progress = 0.0
    }

    /// Short enough to never wait for.
    private static let glideTime = 0.25
    private var glide: Glide?
    var isGliding: Bool { glide != nil }

    /// It can glide there, to show which way it turns, which takes `advanceGlide`.
    mutating func look(from direction: SpaceDirection, glides: Bool = false) {
        guard glides, direction != viewport.direction else {
            glide = nil
            viewport.direction = direction
            return
        }
        glide = Glide(start: viewport.direction, goal: direction, current: viewport.direction)
    }

    mutating func advanceGlide(by seconds: Double) {
        // Dragging or going home takes over.
        guard var glide, glide.current == viewport.direction else {
            self.glide = nil
            return
        }
        glide.progress += seconds / Self.glideTime
        guard glide.progress < 1 else {
            viewport.direction = glide.goal
            self.glide = nil
            return
        }
        // Starts and ends slowly, and takes the shorter way around.
        let part = glide.progress * glide.progress * (3 - 2 * glide.progress)
        let (start, goal) = (glide.start, glide.goal)
        glide.current = SpaceDirection(
            yaw: start.yaw + part * (goal.yaw - start.yaw).remainder(dividingBy: 2 * .pi),
            pitch: start.pitch + part * (goal.pitch - start.pitch)
        )
        viewport.direction = glide.current
        self.glide = glide
    }

    // MARK: Search

    mutating func center(on point: SearchPoint) {
        search.center(on: point, viewport: &viewport)
    }

    mutating func centerOnResult(meshes: [PlottedFunction.ID: SpaceMesh]) {
        guard isSearchPresented, area.size != .zero else { return }
        search.centerOnResult(in: functions, viewport: &viewport, scale: scale, meshes: meshes)
    }
}

/// What the menu bar can do with the 3D graph of the window in front.
struct SpaceCommandTarget: Equatable {
    let direction: SpaceDirection
    let isOrthographic: Bool
    let isSurfaceGridShown: Bool
    let hasWalls: Bool
    let tracesSurfaces: Bool
    @IgnoredWhenComparing var change: ((inout SpaceExplorer) -> Void) -> Void
}

extension FocusedValues {
    /// Missing in the other modes.
    @Entry var spaceCommandTarget: SpaceCommandTarget?
}
