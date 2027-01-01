import Foundation
import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor struct WindowFileTests {
    private static let size = CGSize(width: 800, height: 600)

    private func reopened(_ content: WindowContent) throws -> WindowContent {
        try WindowFile.content(from: WindowFile.data(for: content))
    }

    private func content(_ json: String) throws -> WindowContent {
        try WindowFile.content(from: Data(json.utf8))
    }

    /// With something else than usual everywhere.
    private var full: WindowContent {
        var content = WindowContent()
        content.mode = .space
        var equation = PlottedFunction("y = \\frac{x^{2}}{3}")
        equation.style = CurveStyle(
            colorIndex: 3, customColor: Color(.sRGB, red: 0.25, green: 0.5, blue: 0.75), thickness: 4.5,
            lineStyle: .dashed
        )
        equation.isVisible = false
        var table = PlottedFunction(colorIndex: 1)
        table.typing.table = DataTable(
            texts: [["1", "2"], ["", ""], ["3", "sqrt(4)"]], showsBestFit: true, dimensions: .two
        )
        var note = PlottedFunction(colorIndex: 2)
        note.typing.noteText = "Two lines\nand “quotes”"
        content.graphRows = [equation, table, note].map { WindowContent.Row($0) }
        content.graphViewport = GraphViewport(center: CGPoint(x: -1.25, y: 1e-7), scale: 123.456)
        content.isGraphGridShown = false
        content.spaceRows = [WindowContent.Row(PlottedFunction("z = x y", dimensions: .three))]
        content.spaceViewport = SpaceViewport(
            center: SpacePoint(1, -2, 3.5), radius: 0.125, direction: SpaceDirection(yaw: 1.1, pitch: -0.4),
            isOrthographic: true, hasWalls: true
        )
        content.isSpaceGridShown = false
        content.isSurfaceGridShown = true
        return content
    }

    /// Cells have a new identity each time, so tables are compared by their text.
    @Test func everythingIsKept() throws {
        let old = full, new = try reopened(old)
        #expect(new.mode == .space)
        #expect(new.graphRows.count == 3)
        #expect(new.graphRows[0].typing == old.graphRows[0].typing && !new.graphRows[0].isVisible)
        let style = new.graphRows[0].style
        #expect(style.colorIndex == 3 && style.thickness == 4.5 && style.lineStyle == .dashed)
        #expect(style.customColor?.hex == old.graphRows[0].style.customColor?.hex)
        let table = try #require(new.graphRows[1].typing.table)
        #expect(table.texts == [["1", "2"], ["", ""], ["3", "sqrt(4)"]] && table.showsBestFit)
        // The blank one to go on with.
        #expect(table.rows.count == 4)
        #expect(new.graphRows[2].typing.noteText == "Two lines\nand “quotes”")
        #expect(new.graphViewport == old.graphViewport && !new.isGraphGridShown)
        #expect(new.spaceRows == old.spaceRows && new.spaceViewport == old.spaceViewport)
        #expect(!new.isSpaceGridShown && new.isSurfaceGridShown)
        #expect(try WindowFile.data(for: new) == WindowFile.data(for: old))
    }

    @Test func newWindowIsKept() throws {
        #expect(try reopened(WindowContent()) == WindowContent())
    }

    @Test func rowsWorkAgain() throws {
        var content = WindowContent()
        content.graphRows = functions("a = 2", "y = a x").map { WindowContent.Row($0) }
        let functions = [PlottedFunction](try reopened(content).graphRows, for: .two)
        guard case .function = functions[1].statement else {
            Issue.record("\(String(describing: functions[1].statement))")
            return
        }
    }

    // MARK: Files from elsewhere

    @Test func missingPartsAreAsInANewWindow() throws {
        #expect(try content(#"{"version": 1}"#) == WindowContent())
        #expect(try content(#"{"version": 1, "mode": "hologram", "later": [1]}"#) == WindowContent())
        #expect(try content(#"{"version": 1, "graph": {"rows": [{}]}}"#) == WindowContent())
    }

    @Test(arguments: ["", "{", "[]", "{}", #"{"version": "1"}"#, #"{"version": 0}"#, #"{"version": 1, "graph": 3}"#])
    func brokenFilesAreNotOpened(json: String) {
        #expect(throws: CocoaError.self) { try content(json) }
    }

    @Test func newerFilesAreNotOpened() {
        #expect(throws: WindowFile.ReadError.newerVersion) {
            try content(#"{"version": 2, "graph": "something else"}"#)
        }
    }

    @Test func numbersStayInRange() throws {
        let content = try content("""
            {"version": 1,
             "graph": {"rows": [{"text": "x", "color": 99, "thickness": -3, "line": "Wavy", "customColor": [1]}],
                       "center": [1], "scale": 1e300},
             "space": {"radius": 0, "center": [1e300, 0, 0], "direction": [1e9, 50]},
             "fractal": {"detail": 1e9, "palette": {"id": "x", "name": "x", "colors": [-1]},
                         "visits": [{"formula": "mandelbrot", "point": [1]}]}}
            """)
        let style = content.graphRows[0].style
        #expect(style == CurveStyle(
            colorIndex: PlottedFunction.palette.count - 1, thickness: 1, lineStyle: .solid
        ))
        #expect(GraphViewport.scaleRange.contains(content.graphViewport.scale))
        #expect(content.graphViewport.center == GraphViewport().center)
        #expect(SpaceViewport.radiusRange.contains(content.spaceViewport.region.radius))
        #expect(content.spaceViewport.region.center.x.isFinite)
        #expect(abs(content.spaceViewport.direction.pitch) <= .pi / 2 + 1e-9)
        #expect(content.fractal.palette == FractalPalette.all[0] && content.fractal.visits.isEmpty)
        let explorer = FractalExplorer(content.fractal, formulas: [], palettes: FractalPalette.all)
        #expect(FractalExplorer.detailRange.contains(explorer.detail))
    }

    // MARK: Fractals

    private func reopened(
        _ explorer: FractalExplorer, formulas: [FractalFormula] = [], palettes: [FractalPalette] = FractalPalette.all
    ) throws -> FractalExplorer {
        var content = WindowContent()
        content.fractal = explorer.content
        return FractalExplorer(try reopened(content).fractal, formulas: formulas, palettes: palettes)
    }

    @Test func fractalsAreLeftWhereTheyWere() throws {
        var old = FractalExplorer()
        old.choose(.burningShip)
        old.setViewport(
            GraphViewport(
                center: CGPoint(x: -1.7623456789012345, y: -0.028), scale: 3.2e9,
                scaleRange: FractalSet.scaleRange
            ), in: Self.size
        )
        old.choose(.mandelbrot)
        old.swap()
        old.palette = FractalPalette.all[4]
        old.detail = 3
        old.isGridShown = true
        old.isThumbnailHidden = true
        old.thumbnailCorner = .topRight
        var new = try reopened(old)
        #expect(new.content == old.content)
        #expect(new.isJuliaLarge && new.formula.id == .mandelbrot && new.palette == FractalPalette.all[4])
        // Also of the formula that isn't shown.
        new.swap()
        new.choose(.burningShip)
        let viewport = new.viewport(in: Self.size)
        #expect(viewport.center.x == -1.7623456789012345 && viewport.scale == 3.2e9)
    }

    @Test func anglesAreKept() throws {
        var old = FractalExplorer()
        old.changeViewport(in: Self.size) { $0.turn(to: 0.5) }
        old.swap()
        old.changeViewport(in: Self.size) { $0.zoom(by: 2) }
        var new = try reopened(old)
        #expect(new.content == old.content && new.viewport(in: Self.size).angle == 0)
        new.swap()
        #expect(new.viewport(in: Self.size).angle == 0.5)

        // Upright ones are as before.
        var content = WindowContent()
        content.fractal = old.content
        let text = String(decoding: try WindowFile.data(for: content), as: UTF8.self)
        #expect(text.components(separatedBy: "\"angle\"").count == 2)
    }

    @Test func strangeAnglesAreFine() throws {
        for (angle, expected) in [("", 0.0), (#", "angle": 1e300"#, nil), (#", "angle": 7.283185307179586"#, 1)] {
            let content = try content("""
                {"version": 1, "fractal": {"visits": [
                    {"formula": "mandelbrot", "point": [0, 0], "view": {"center": [0, 0], "scale": 300\(angle)}}
                ]}}
                """)
            let explorer = FractalExplorer(content.fractal, formulas: [], palettes: FractalPalette.all)
            let viewport = explorer.viewport(in: Self.size)
            #expect(viewport.scale == 300 && abs(viewport.angle) <= .pi)
            if let expected { #expect(abs(viewport.angle - expected) < 1e-9) }
        }
    }

    /// Before all of one's own had a name, there was one that was only typed.
    @Test func olderFilesHaveTheirFormulas() throws {
        let content = try content("""
            {"version": 1, "fractal": {
                "formula": "custom",
                "custom": {"text": "z^3 + ", "start": "0.1", "readableText": "z^3 + c", "readableStart": [0.1, 0]},
                "savedFormula": {"id": "a", "name": "Mine", "text": "z^4 + c", "start": "0", "point": [0, 1]},
                "visits": [{"formula": "custom", "point": [0.25, 0.5]}]
            }}
            """)
        let explorer = FractalExplorer(content.fractal, formulas: [], palettes: FractalPalette.all)
        #expect(explorer.formula.name == "My Formula" && explorer.formula.text == "z^3 + c")
        #expect(explorer.formula.rule.start == Complex(re: 0.1, im: 0))
        #expect(explorer.c == Complex(re: 0.25, im: 0.5))
        #expect(explorer.fileFormulas.map(\.name) == ["Mine", "My Formula"])
        #expect(try reopened(explorer).content == explorer.content)
    }

    /// As on another Mac, or after it was deleted.
    @Test func formulasAreInTheFile() throws {
        let saved = SavedFormula(
            id: "mine", name: "Mine", text: "z^4 + c", start: "1/2", point: Complex(re: 0.5, im: 0.5)
        )
        let formula = try FractalFormula.saved(saved)
        var old = FractalExplorer()
        old.open(formula)
        old.c = Complex(re: 0.1, im: 0.2)
        let known = try reopened(old, formulas: [formula])
        #expect(known.formula.id == .saved("mine") && known.fileFormulas.isEmpty)
        var new = try reopened(old)
        #expect(new.formula.id == .saved("mine") && new.formula.name == "Mine" && new.c == old.c)
        #expect(new.formula.rule == formula.rule && new.content == old.content)
        // Also once another one is in use.
        new.choose(.cubic)
        new = try reopened(new)
        #expect(new.formula.id == .cubic && new.fileFormulas.map(\.name) == ["Mine"])

        // Another formula by now.
        var changed = saved
        changed.text = "z^5 + c"
        let other = try reopened(old, formulas: [try FractalFormula.saved(changed)])
        #expect(other.formula.rule == formula.rule && other.formula.name == "Mine")
        #expect(other.formula.id != .saved("mine") && other.c == old.c)
    }

    @Test func palettesAreInTheFile() throws {
        let mine = FractalPalette(id: "mine", name: "Mine", stops: [0x112233, 0x445566])
        var old = FractalExplorer()
        old.palette = mine
        #expect(try reopened(old).palette == mine)
        // One that was changed since stays as it is in the library and in the file.
        let changed = FractalPalette(id: "mine", name: "Mine", stops: [0, 0xFFFFFF])
        let new = try reopened(old, palettes: FractalPalette.all + [changed])
        #expect(new.palette.stops == mine.stops && new.palette.id != "mine")
    }
}
