import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// The sheet in a window of its own, as the tests never show sheets.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct ExportSheetTests {
    private static let size = CGSize(width: 800, height: 650)

    private func scene(_ mode: AppMode) -> ExportScene {
        let content: ExportScene.Content = switch mode {
        case .graph:
            .graph(functions: functions("x^2 - 2", "(x - 2)^2 + (y - 1)^2 < 4"), viewport: GraphViewport())
        case .space:
            .space(
                functions: functions("z = sin(x) cos(y)", dimensions: .three), viewport: SpaceViewport(),
                isSurfaceGridShown: true
            )
        case .fractal:
            .fractal(
                set: .mandelbrot, viewport: FractalSet.mandelbrot.home(in: Self.size), detail: 1,
                palette: FractalExplorer().palette
            )
        }
        return ExportScene(content: content, size: Self.size, isGridShown: true)
    }

    nonisolated private final class Answers { var all: [Bool] = [] }

    private func withSheet(
        _ model: ExportModel, answers: Answers = Answers(), _ body: (NSWindow) async throws -> Void
    ) async throws {
        try await withVoiceOver {
            let window = ExportWindow(model: model) { answers.all.append($0) }
            window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            try await updateWindows(for: .milliseconds(500))
            try await body(window)
        }
    }

    /// Kept in the results of the tests, to look at them.
    private func record(_ window: NSWindow, _ name: String) async throws {
        try await updateWindows(for: .milliseconds(700))
        // With the background of the window.
        try #require(window.contentView?.superview).picture(named: name)
    }

    private func press(_ name: String, in window: NSWindow) async throws {
        let elements = window.spokenElements
        try #require(elements.first { $0.name == name }, "\(name) in \(elements.compactMap(\.name))").press()
        try await updateWindows(for: .milliseconds(200))
    }

    // MARK: Looks

    @Test(arguments: AppMode.allCases) func picturesOfTheSheet(mode: AppMode) async throws {
        let model = ExportModel(scene: scene(mode))
        try await withSheet(model) { window in
            try await record(window, "\(mode)-window")
            model.options.shape = .story
            model.guides = .thirds
            try await record(window, "\(mode)-story")
            model.options.shape = .banner
            model.subjectKind = model.framing.subjects[1].kind
            model.horizontal = .right
            model.options.isDark = true
            try await record(window, "\(mode)-banner")
            model.options.shape = .custom
            window.setContentSize(NSSize(width: 760, height: 520))
            try await record(window, "\(mode)-custom")
        }
    }

    @Test func pictureOfTheSheetForAModel() async throws {
        let model = ExportModel(scene: scene(.space), options: ExportOptions(format: .stl, shape: .phone))
        try await withSheet(model) { window in
            #expect(!model.isPicture)
            try await record(window, "space-stl")
        }
    }

    /// Of Liquid Glass, where the system has them.
    @Test(arguments: AppMode.allCases) func segmentsAreGlass(mode: AppMode) async throws {
        guard #available(macOS 27, *) else { return }
        try await withSheet(ExportModel(scene: scene(mode))) { window in
            let roles = window.segmentedControls.map(\.role)
            #expect(!roles.isEmpty && roles.allSatisfy { $0 == .tabs })
        }
    }

    /// The system doesn't dim those of Liquid Glass.
    @Test func disabledSegmentsLookDisabled() async throws {
        func picture(isDisabled: Bool) async throws -> Data? {
            let window = NSWindow(size: NSSize(width: 200, height: 60))
            defer { window.close() }
            window.show(
                Picker("Appearance", selection: .constant(false)) {
                    Text("Light").tag(false)
                    Text("Dark").tag(true)
                }
                .segmentedPicker()
                .disabled(isDisabled)
            )
            try await updateWindows(for: .milliseconds(300))
            let view = try #require(window.contentView)
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return bitmap.tiffRepresentation
        }
        let enabled = try await picture(isDisabled: false)
        #expect(try await picture(isDisabled: false) == enabled)
        #expect(try await picture(isDisabled: true) != enabled)
    }

    // MARK: Controls

    @Test func controlsPlaceThePlot() async throws {
        let model = ExportModel(scene: scene(.graph))
        model.options.shape = .square
        model.subjectKind = .plots
        try await withSheet(model) { window in
            try await press("Zoom In", in: window)
            #expect(model.fit == nil && model.horizontal == .center)
            let scale = model.framing.viewport.scale
            try await press("Zoom Out", in: window)
            #expect(model.framing.viewport.scale < scale)
            try await press("Reset View", in: window)
            #expect(model.subjectKind == .view && model.fit == .whole)
        }
    }

    @Test func fractalIsTurned() async throws {
        let model = ExportModel(scene: scene(.fractal))
        model.options.shape = .square
        try await withSheet(model) { window in
            try await press("Rotate Left", in: window)
            #expect(model.angle == .pi / 2)
            let inputView = try #require(window.graphInputs.first)
            let scale = inputView.bounds.width / model.framing.size.width, pointer = CGPoint(x: 40, y: 90)
            func place() -> CGPoint {
                guard case .fractal(_, let viewport, _, _) = model.framedScene.content else { return .zero }
                return viewport.mathPoint(
                    at: CGPoint(x: pointer.x / scale, y: pointer.y / scale), in: model.framing.size
                )
            }
            let start = place()
            for _ in 0..<35 { inputView.input.onRotate(-.pi / 180, pointer) }
            let end = place()
            #expect(abs((model.angle ?? 0) - .pi / 3) < 1e-9)
            #expect(abs(start.x - end.x) < 0.01 && abs(start.y - end.y) < 0.01)
            try await record(window, "fractal-turned")

            let preview = try #require(window.spokenElements.first { $0.name == "Preview" })
            #expect(preview.text("accessibilityValue")?.hasSuffix("Rotated 60° left") == true)
            #expect(Set(preview.actions.map(\.name)).isSuperset(of: ["Rotate Left", "Rotate Right"]))
            window.setContentSize(NSSize(width: 760, height: 520))
            try await record(window, "fractal-narrow")
        }
        // Graphs have no such buttons.
        for mode in [AppMode.graph, .space] {
            try await withSheet(ExportModel(scene: scene(mode))) { window in
                #expect(!window.spokenElements.contains { $0.name?.hasPrefix("Rotate") == true })
            }
        }
    }

    @Test func buttonsAnswer() async throws {
        let answers = Answers()
        try await withSheet(ExportModel(scene: scene(.graph)), answers: answers) { window in
            try await press("Export…", in: window)
            try await press("Cancel", in: window)
            #expect(answers.all == [true, false])
        }
    }

    /// In front of a window, which is transparent and also far away from the screen.
    @Test(.enabled(if: HiddenWindows.areWanted), .voiceOver, arguments: ["Export…", "Cancel"])
    func sheetClosesWithTheAnswer(button: String) async throws {
        HiddenWindows.opensExportSheets = true
        defer { HiddenWindows.opensExportSheets = false }
        let parent = NSWindow(size: CGSize(width: 400, height: 300), styleMask: [.borderless])
        parent.setFrameOrigin(CGPoint(x: -20_000, y: -20_000))
        parent.orderFront(nil)
        defer { parent.close() }
        let model = ExportModel(scene: scene(.graph))
        let answer = Task { await ExportWindow.choose(model, in: parent) }
        try await waitUntil { parent.attachedSheet != nil }
        let sheet = try #require(parent.attachedSheet)
        #expect(sheet is ExportWindow && sheet.alphaValue == 0)
        try await updateWindows(for: .milliseconds(500))
        try await press(button, in: sheet)
        #expect(await answer.value == (button == "Export…"))
        try await updateWindows(for: .milliseconds(300))
        #expect(parent.attachedSheet == nil && !sheet.isVisible)
    }

    /// The picture is smaller in the sheet, and what is under the mouse stays there.
    @Test func draggingFollowsTheMouse() async throws {
        let model = ExportModel(scene: scene(.graph))
        model.options.shape = .tablet
        try await withSheet(model) { window in
            let inputView = try #require(window.graphInputs.first)
            let scale = inputView.bounds.width / model.framing.size.width
            #expect(scale < 1 && abs(inputView.bounds.height / model.framing.size.height - scale) < 0.01)
            func point() -> CGPoint {
                let point = model.framing.viewport.screenPoint(x: 0, y: 0, in: model.framing.size)
                return CGPoint(x: point.x * scale, y: point.y * scale)
            }
            let start = point()
            inputView.input.onPan(CGSize(width: 20, height: 0))
            inputView.input.onPan(CGSize(width: 3, height: 40))
            #expect(abs(point().x - start.x - 23) < 0.1 && abs(point().y - start.y - 40) < 0.1)
            #expect(model.horizontal == nil && model.vertical == nil)
            // Back to where it was aligned.
            inputView.input.onPan(CGSize(width: -20, height: -40))
            #expect(model.horizontal == .center && model.vertical == .center && model.snap.x != nil)
            inputView.input.onPanEnd()
            #expect(model.snap == PictureFraming.Snap() && abs(point().x - start.x) < 0.01)

            let pointer = CGPoint(x: 30 / scale, y: 50 / scale), size = model.framing.size
            let before = model.framing.viewport.mathPoint(at: pointer, in: size)
            inputView.input.onZoom(2, CGPoint(x: 30, y: 50))
            let after = model.framing.viewport.mathPoint(at: pointer, in: size)
            // The view has whole pixels, so the scale from its size is only about right.
            #expect(abs(before.x - after.x) < 0.01 && abs(before.y - after.y) < 0.01)
        }
    }

    @Test func cubeTurnsAndMoves() async throws {
        let model = ExportModel(scene: scene(.space))
        model.options.shape = .phone
        try await withSheet(model) { window in
            let direction = model.scene.spaceViewport?.direction, viewport = model.framing.viewport
            window.graphInputs.first?.input.onPan(CGSize(width: 40, height: 10))
            #expect(model.scene.spaceViewport?.direction != direction && model.framing.viewport == viewport)
            let turned = model.scene.spaceViewport?.direction
            window.graphInputs.first?.input.onMove?(CGSize(width: 40, height: 10))
            #expect(model.scene.spaceViewport?.direction == turned && model.framing.viewport != viewport)
            window.graphInputs.first?.input.onPanEnd()
            model.movesCube = true
            try await updateWindows(for: .milliseconds(200))
            let moved = model.framing.viewport
            window.graphInputs.first?.input.onPan(CGSize(width: 40, height: 10))
            #expect(model.scene.spaceViewport?.direction == turned && model.framing.viewport != moved)
        }
    }

    // MARK: Choices

    @Test func shapesStartUnturned() {
        let model = ExportModel(scene: scene(.graph))
        #expect(!model.isPortrait)
        model.options.shape = .phone
        #expect(model.isPortrait)
        model.isPortrait = false
        #expect(model.framing.size == CGSize(width: 874, height: 402))
        model.options.shape = .story
        #expect(model.isPortrait)
        model.options.shape = .custom
        model.options.customPixels = CGSize(width: 1000, height: 400)
        model.isPortrait = true
        #expect(model.options.customPixels == CGSize(width: 400, height: 1000) && model.isPortrait)
    }

    /// Choices for a mode that the next one doesn't have.
    @Test func formatFitsTheMode() {
        #expect(ExportModel(scene: scene(.fractal), options: ExportOptions(format: .stl)).options.format == .png)
        #expect(ExportModel(scene: scene(.space), options: ExportOptions(format: .stl)).options.format == .stl)
    }

    @Test func gridCanBeLeftOut() {
        for mode in AppMode.allCases {
            let model = ExportModel(scene: scene(mode))
            #expect(model.isGridShown)
            model.isGridShown = false
            #expect(!model.framedScene.isGridShown && model.framedScene.mode == mode)
        }
    }
}
