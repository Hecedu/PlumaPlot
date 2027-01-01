import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized, .takesTurnsWithWindows) final class SpaceViewTests {
    private static let size = NSSize(width: 700, height: 600)

    private let window = NSWindow(size: size, styleMask: [.titled, .fullSizeContentView])

    isolated deinit { window.close() }

    @Observable final class Model {
        var explorer = SpaceExplorer()
        var isSidebarPresented = true
        let meshes = SpaceMeshUpdater()

        init(_ texts: String...) {
            explorer.functions = functions(texts, dimensions: .three)
        }
    }

    private struct Host: View {
        @Bindable var model: Model
        /// Gets the middle of what the sidebar leaves in view.
        var onMiddleChange: (Double) -> Void = { _ in }

        var body: some View {
            SpaceView(
                explorer: $model.explorer, meshes: model.meshes,
                onAreaChange: {
                    model.explorer.area = $0
                    onMiddleChange($0.visibleSize.width / 2)
                },
                onAddFunction: {}
            )
        }
    }

    private func open(_ view: some View) async throws {
        window.show(view)
        try await updateWindows(for: .milliseconds(400))
    }

    private func wait(for condition: () -> Bool) async throws {
        try await waitUntil(condition)
        #expect(condition())
    }

    private func drag(
        from start: CGPoint, by change: CGSize, flags: NSEvent.ModifierFlags = [], isTracing: Bool = false
    ) async throws {
        for (type, part) in [
            (NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseDragged, 0.5), (.leftMouseDragged, 1),
            (.leftMouseUp, 1),
        ] {
            let location = NSPoint(
                x: start.x + part * change.width, y: Self.size.height - start.y - part * change.height
            )
            let event = try NSEvent.mouse(type, at: location, in: window, modifiers: flags)
            if type == .leftMouseDragged, !isTracing {
                // Events made by AppKit have no distance, and others have no window.
                let copy = try #require(event.cgEvent?.copy())
                copy.setIntegerValueField(.mouseEventDeltaX, value: Int64(change.width / 2))
                copy.setIntegerValueField(.mouseEventDeltaY, value: Int64(change.height / 2))
                window.graphInputs.first?.mouseDragged(with: try #require(NSEvent(cgEvent: copy)))
            } else {
                window.sendEvent(event)
            }
            try await updateWindows(for: .milliseconds(30))
        }
    }

    @Test func eachChangeOfTheViewGetsItsMesh() async throws {
        let model = Model("x^2 + y^2", "z > a", "a = 2")
        try await open(Host(model: model))
        // The slider has no mesh.
        try await wait { model.meshes.found.count == 2 && !model.meshes.isUpdating }
        model.explorer.viewport.zoom(by: 2)
        try await wait {
            !model.meshes.isUpdating
                && model.meshes.found.values.allSatisfy { $0.result.region == model.explorer.viewport.region }
        }
        model.explorer.functions.removeFirst()
        try await wait { model.meshes.found.count == 1 }
    }

    @Test func slidersChangeMeshes() async throws {
        let model = Model("z = a + 0x", "a = 2")
        try await open(Host(model: model))
        func height() -> Float? {
            model.meshes.found[model.explorer.functions[0].id]?.result.vertices.first?.position.z
        }
        try await wait { height() == 0.4 }
        model.explorer.functions[1].text = "a = 1"
        try await wait { height() == 0.2 }
    }

    @Test func dragsTurnOrMove() async throws {
        let model = Model("x + y")
        try await open(Host(model: model))
        try await wait { model.meshes.found.count == 1 }
        let start = model.explorer.viewport
        try await drag(from: CGPoint(x: 350, y: 300), by: CGSize(width: 40, height: 20))
        #expect(model.explorer.viewport.direction != start.direction)
        #expect(model.explorer.viewport.region == start.region)

        let turned = model.explorer.viewport
        try await drag(from: CGPoint(x: 350, y: 300), by: CGSize(width: 40, height: 20), flags: .shift)
        #expect(model.explorer.viewport.direction == turned.direction)
        #expect(model.explorer.viewport.region.center != turned.region.center)
        #expect(model.explorer.viewport.region.radius == turned.region.radius)
    }

    @Test func surfacesAreTracedWithTheButtonOn() async throws {
        let model = Model("x/3 + y/3")
        model.explorer.tracesSurfaces = true
        try await open(Host(model: model))
        try await wait { model.meshes.found.count == 1 }
        let start = model.explorer.viewport
        for isTracing in [true, false] {
            try await drag(
                from: CGPoint(x: 350, y: 300), by: CGSize(width: 20, height: 6), isTracing: isTracing
            )
            #expect(model.explorer.viewport == start)
        }
        // Next to it.
        try await drag(from: CGPoint(x: 350, y: 20 + 60), by: CGSize(width: 20, height: 5))
        #expect(model.explorer.viewport != start)
    }

    /// The cube is in the bottom right corner.
    @Test func viewCubeIsClickedAndDragged() async throws {
        let model = Model("x + y")
        model.explorer.viewport.direction = .front
        try await open(Host(model: model))
        let frame = CGRect(
            x: Self.size.width - 8 - ViewCubeLayout.size.width,
            y: Self.size.height - 12 - ViewCubeLayout.size.height,
            width: ViewCubeLayout.size.width, height: ViewCubeLayout.size.height
        )
        func place(of part: ViewCubePart) -> CGPoint {
            let layout = ViewCubeLayout(viewport: model.explorer.viewport)
            let point = layout.projection.project(unit: 0.8 * part.place).point
            return CGPoint(x: frame.minX + point.x, y: frame.minY + point.y)
        }
        // The upper edge of the front, and then the top from there.
        let edge = ViewCubePart(x: 0, y: -1, z: 1)
        try await drag(from: place(of: edge), by: .zero, isTracing: true)
        try await wait { model.explorer.viewport.direction == edge.direction }
        try await drag(from: place(of: .top), by: .zero, isTracing: true)
        try await wait { model.explorer.viewport.direction == .above }

        model.explorer.viewport.direction = .front
        try await updateWindows(for: .milliseconds(100))
        let region = model.explorer.viewport.region
        try await drag(from: place(of: .front), by: CGSize(width: 20, height: 10), isTracing: true)
        let turned = model.explorer.viewport.direction
        #expect(turned.yaw < SpaceDirection.front.yaw && turned.pitch > 0)
        #expect(model.explorer.viewport.region == region && !model.explorer.isGliding)
    }

    @Test func glidesToADirection() {
        var explorer = SpaceExplorer()
        explorer.viewport.direction = SpaceDirection(yaw: 3, pitch: 0)
        // The shorter way is over the back.
        let goal = SpaceDirection(yaw: -3, pitch: 1)
        explorer.look(from: goal, glides: true)
        #expect(explorer.isGliding && explorer.viewport.direction.yaw == 3)
        explorer.advanceGlide(by: 0.125)
        #expect(abs(explorer.viewport.direction.yaw - .pi) < 1e-9)
        #expect(abs(explorer.viewport.direction.pitch - 0.5) < 1e-9)
        explorer.advanceGlide(by: 1)
        #expect(!explorer.isGliding && explorer.viewport.direction == goal)

        // Turning it by hand takes over, and so does another choice.
        explorer.look(from: .front, glides: true)
        explorer.advanceGlide(by: 0.1)
        explorer.viewport.turn(by: CGSize(width: 5, height: 5))
        let turned = explorer.viewport.direction
        explorer.advanceGlide(by: 0.1)
        #expect(!explorer.isGliding && explorer.viewport.direction == turned)
        explorer.look(from: .front, glides: true)
        explorer.look(from: .side)
        #expect(!explorer.isGliding && explorer.viewport.direction == .side)
    }

    private struct SidebarHost: View {
        @Bindable var model: Model
        let onMiddleChange: (Double) -> Void

        var body: some View {
            Host(model: model, onMiddleChange: onMiddleChange)
                .inspector(isPresented: $model.isSidebarPresented) { Color.clear.inspectorColumnWidth(240) }
        }
    }

    /// The system moves the sidebar in many small steps, and the cube is in the middle after each.
    @Test func cubeFollowsTheSidebar() async throws {
        let model = Model("x + y")
        var middles: [Double] = []
        try await open(SidebarHost(model: model) { middles.append($0) })
        let width = try #require(window.contentView).bounds.width
        let region = model.explorer.viewport.region
        // The system skips steps while other tests keep the processor busy.
        var stepCounts = [false: 0, true: 0]
        for _ in 0..<8 where stepCounts.values.contains(where: { $0 <= 5 }) {
            for isOpen in [false, true] {
                let start = try #require(middles.last)
                #expect(isOpen ? start == width / 2 : start < width / 2 - 50)
                middles = [start]
                model.isSidebarPresented = isOpen
                try await updateWindows(for: .seconds(1))
                let last = try #require(middles.last)
                #expect(isOpen ? last < width / 2 - 50 : last == width / 2)
                // Without going back.
                #expect(middles == (isOpen ? middles.sorted(by: >) : middles.sorted()))
                stepCounts[isOpen] = max(stepCounts[isOpen]!, middles.count)
            }
        }
        #expect(stepCounts.values.allSatisfy { $0 > 5 }, "\(stepCounts)")
        #expect(model.explorer.viewport.region == region)
    }

    /// The cube, as it is drawn, for any width of the sidebar.
    @Test(arguments: [0.0, 300]) func cubeIsInTheMiddleOfTheRest(coveredWidth: Double) {
        let size = CGSize(width: 900, height: 600)
        let view = SpaceGraphView(functions: [], viewport: .constant(SpaceViewport()), coveredWidth: coveredWidth)
        let picture = view.picture(size: size, scale: 1, meshes: [:], environment: EnvironmentValues())
        #expect(picture.projection.middle == CGPoint(x: (900 - coveredWidth) / 2, y: 300))
    }

    @Test func homeAndDirections() {
        var explorer = SpaceExplorer()
        #expect(explorer.isGridShown && !explorer.isSurfaceGridShown)
        explorer.area = GraphArea(size: CGSize(width: 900, height: 600), coveredWidth: 300)
        explorer.look(from: .above)
        #expect(explorer.viewport.direction == .above)
        explorer.viewport.zoom(by: 3)
        explorer.goHome()
        #expect(explorer.viewport == SpaceViewport())
        explorer.viewport.isOrthographic = true
        explorer.viewport.hasWalls = true
        explorer.viewport.zoom(by: 3)
        explorer.goHome()
        #expect(explorer.viewport.region == SpaceRegion() && explorer.viewport.isOrthographic)
        #expect(explorer.viewport.hasWalls)
        for direction in ArrowDirection.allCases { explorer.viewport.direction.turn(direction) }
        #expect(abs(explorer.viewport.direction.yaw - SpaceDirection.angled.yaw) < 1e-9)
    }

    /// Each mode has rows of its own, and only the ones in front can be edited.
    @Test(arguments: [AppMode.graph, .space]) func onlyTheSidebarInFrontIsUsed(mode: AppMode) async throws {
        try await open(ContentView(mode: mode).frame(width: 700, height: 600))
        func fields() -> [NSTextField] { window.textFields.filter(\.isEnabled) }
        try await wait { fields().count == 1 }
        let field = try #require(fields().first)
        try await wait { field.currentEditor() != nil }
    }

    @Test func narrowestWindowHasRoomForTheButtons() {
        let buttons = HStack(spacing: 8) {
            ZoomControls(onZoom: { _ in }, onHome: {})
            GridButton(isGridShown: .constant(true))
            ViewOptionsButton(
                isOrthographic: .constant(false), isSurfaceGridShown: .constant(false), hasWalls: .constant(false)
            )
            TraceButton(tracesSurfaces: .constant(false))
            PanelButtons(isSearchPresented: .constant(false), isSidebarPresented: .constant(false))
        }
        #expect(NSHostingController(rootView: buttons).view.fittingSize.width <= 360 - 24)
    }

    @Test func blankRowIsUsedFirst() {
        var functions = [PlottedFunction(colorIndex: 0, dimensions: .three)]
        functions[0].isVisible = false
        let first = functions.showBlank(for: .three)
        #expect(first == functions[0].id && functions[0].isVisible && functions.count == 1)
        functions[0].text = "x"
        let second = functions.showBlank(for: .three)
        #expect(functions.map(\.id) == [first, second] && functions[1].dimensions == .three)
    }
}
