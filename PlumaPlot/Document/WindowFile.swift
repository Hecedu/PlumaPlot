//
//  WindowFile.swift
//  PlumaPlot
//

import SwiftUI

/// A window as JSON. The names in it never change, as they are in files.
///
/// Anything but the version can be missing or unknown, and is then as in a new window.
nonisolated struct WindowFile: Codable {
    static let currentVersion = 1

    struct Row: Codable {
        /// One of these three.
        var text: String?
        var table: Table?
        var note: String?

        /// Its place in the palette.
        var color: Int?
        /// Red, green and blue from 0 to 1, in place of one from the palette.
        var customColor: [Double]?
        var thickness: Double?
        var line: String?
        var isHidden: Bool?
    }

    struct Table: Codable {
        var rows: [[String]]
        var hasBestFit: Bool?
    }

    struct Graph: Codable {
        var rows: [Row]?
        var center: [Double]?
        /// Points on screen for each unit.
        var scale: Double?
        var hasGrid: Bool?
    }

    struct Space: Codable {
        var rows: [Row]?
        var center: [Double]?
        /// Half a side of the cube.
        var radius: Double?
        /// Around the z axis and up, in radians.
        var direction: [Double]?
        var isOrthographic: Bool?
        var hasGrid: Bool?
        var hasSurfaceGrid: Bool?
        /// Between the steps of functions that jump.
        var hasWalls: Bool?
    }

    struct Fractal: Codable {
        struct View: Codable {
            var center: [Double]
            var scale: Double
            /// Counterclockwise, in radians. Missing if it is upright.
            var angle: Double?
        }

        struct Visit: Codable {
            var formula: String
            var point: [Double]
            var view: View?
            var juliaView: View?
        }

        /// One's own, which the app may not have.
        struct Formula: Codable {
            var id: String
            var name: String
            var text: String
            var start: String
            var point: [Double]
        }

        /// The one that was typed, before all of them had a name.
        struct Custom: Codable {
            var text: String
            var start: String
            /// The last one that could be read.
            var readableText: String?
        }

        struct Palette: Codable {
            var id: String
            var name: String
            var colors: [Int]
        }

        var formula: String?
        var savedFormulas: [Formula]?
        /// Only in older files, like the custom one.
        var savedFormula: Formula?
        var custom: Custom?
        var visits: [Visit]?
        var isJuliaLarge: Bool?
        var smallPicture: String?
        var hidesSmallPicture: Bool?
        var palette: Palette?
        var detail: Double?
        var hasGrid: Bool?
    }

    var version: Int
    var mode: String?
    var graph: Graph?
    var space: Space?
    var fractal: Fractal?

    // MARK: Data

    enum ReadError: LocalizedError {
        case newerVersion

        var errorDescription: String? { "This file was made with a newer version of PlumaPlot." }
        var recoverySuggestion: String? { "To open it, update PlumaPlot." }
    }

    /// The only part that has to be readable to tell that the rest may not be.
    private struct Version: Decodable {
        let version: Int
    }

    static func content(from data: Data) throws -> WindowContent {
        let decoder = JSONDecoder()
        guard let version = try? decoder.decode(Version.self, from: data).version, version > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard version <= currentVersion else { throw ReadError.newerVersion }
        guard let file = try? decoder.decode(Self.self, from: data) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return file.content
    }

    static func data(for content: WindowContent) throws -> Data {
        let encoder = JSONEncoder()
        // The same content always is the same file, and can be compared line by line.
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Self(content))
    }
}

// MARK: - Writing

private nonisolated extension WindowFile {
    init(_ content: WindowContent) {
        version = Self.currentVersion
        mode = content.mode.rawValue
        graph = Graph(
            rows: content.graphRows.map(Row.init),
            center: [content.graphViewport.center.x, content.graphViewport.center.y],
            scale: content.graphViewport.scale, hasGrid: content.isGraphGridShown
        )
        let viewport = content.spaceViewport, center = viewport.region.center
        space = Space(
            rows: content.spaceRows.map(Row.init), center: [center.x, center.y, center.z],
            radius: viewport.region.radius, direction: [viewport.direction.yaw, viewport.direction.pitch],
            isOrthographic: viewport.isOrthographic, hasGrid: content.isSpaceGridShown,
            hasSurfaceGrid: content.isSurfaceGridShown, hasWalls: viewport.hasWalls
        )
        fractal = Fractal(content.fractal)
    }
}

private nonisolated extension WindowFile.Row {
    init(_ row: WindowContent.Row) {
        if let table = row.typing.table {
            self.table = WindowFile.Table(rows: table.texts, hasBestFit: table.showsBestFit)
        } else if let note = row.typing.noteText {
            self.note = note
        } else {
            text = row.typing.text
        }
        color = row.style.colorIndex
        customColor = row.style.customColor.map {
            let color = $0.resolve(in: EnvironmentValues())
            return [color.red, color.green, color.blue].map(Double.init)
        }
        thickness = row.style.thickness
        line = row.style.lineStyle.rawValue
        isHidden = row.isVisible ? nil : true
    }
}

private nonisolated extension WindowFile.Fractal {
    init(_ content: FractalExplorer.Content) {
        func view(_ view: FractalExplorer.Content.View?) -> View? {
            view.map {
                View(center: $0.center.numbers, scale: $0.scale, angle: $0.angle == 0 ? nil : $0.angle)
            }
        }
        formula = content.formulaID.savedName
        if !content.savedFormulas.isEmpty {
            savedFormulas = content.savedFormulas.map {
                Formula(id: $0.id, name: $0.name, text: $0.text, start: $0.start, point: $0.point.numbers)
            }
        }
        visits = content.visits.map {
            Visit(
                formula: $0.formulaID.savedName, point: $0.c.numbers, view: view($0.mandelbrotView),
                juliaView: view($0.juliaView)
            )
        }
        isJuliaLarge = content.isJuliaLarge
        smallPicture = content.thumbnailCorner.rawValue
        hidesSmallPicture = content.isThumbnailHidden
        palette = Palette(id: content.palette.id, name: content.palette.name, colors: content.palette.stops)
        detail = content.detail
        hasGrid = content.isGridShown
    }
}

// MARK: - Reading

private nonisolated extension WindowFile {
    var content: WindowContent {
        var content = WindowContent()
        content.mode = mode.flatMap(AppMode.init) ?? content.mode

        if let graph {
            if let rows = graph.rows { content.graphRows = rows.map { $0.row(for: .two) } }
            let old = content.graphViewport
            content.graphViewport = GraphViewport(
                center: Complex(graph.center)?.point ?? old.center, scale: graph.scale ?? old.scale
            )
            content.isGraphGridShown = graph.hasGrid ?? content.isGraphGridShown
        }
        if let space {
            if let rows = space.rows { content.spaceRows = rows.map { $0.row(for: .three) } }
            let old = content.spaceViewport
            content.spaceViewport = SpaceViewport(
                center: space.center.flatMap {
                    $0.count == 3 ? SpacePoint($0[0], $0[1], $0[2]) : nil
                } ?? old.region.center,
                radius: space.radius ?? old.region.radius,
                direction: space.direction.flatMap {
                    $0.count == 2 ? SpaceDirection(yaw: $0[0], pitch: $0[1]) : nil
                } ?? old.direction,
                isOrthographic: space.isOrthographic ?? old.isOrthographic,
                hasWalls: space.hasWalls ?? old.hasWalls
            )
            content.isSpaceGridShown = space.hasGrid ?? content.isSpaceGridShown
            content.isSurfaceGridShown = space.hasSurfaceGrid ?? content.isSurfaceGridShown
        }
        if let fractal { content.fractal = fractal.content }
        return content
    }
}

private nonisolated extension WindowFile.Row {
    func row(for dimensions: GraphDimensions) -> WindowContent.Row {
        var row = WindowContent.Row()
        if let table {
            row.typing.table = DataTable(
                texts: table.rows, showsBestFit: table.hasBestFit ?? false, dimensions: dimensions
            )
        } else if let note {
            row.typing.noteText = note
        } else {
            row.typing.text = text ?? ""
        }
        row.style.colorIndex = (color ?? 0).clamped(to: 0...PlottedFunction.palette.count - 1)
        if let customColor, customColor.count == 3 {
            row.style.customColor = Color(
                .sRGB, red: customColor[0], green: customColor[1], blue: customColor[2]
            )
        }
        row.style.thickness = (thickness ?? row.style.thickness).clamped(to: PlottedFunction.thicknessRange)
        row.style.lineStyle = line.flatMap(LineStyle.init) ?? .solid
        row.isVisible = isHidden != true
        return row
    }
}

private nonisolated extension WindowFile.Fractal {
    var content: FractalExplorer.Content {
        typealias Content = FractalExplorer.Content
        func view(_ view: View?) -> Content.View? {
            guard let view, let center = Complex(view.center) else { return nil }
            return Content.View(center: center, scale: view.scale, angle: view.angle ?? 0)
        }
        var content = Content()
        if let formula { content.formulaID = FractalFormula.ID(savedName: formula) }
        content.savedFormulas = ((savedFormulas ?? []) + [savedFormula].compactMap(\.self))
            .compactMap { saved in
                Complex(saved.point).map {
                    SavedFormula(id: saved.id, name: saved.name, text: saved.text, start: saved.start, point: $0)
                }
            }
        if let custom {
            // Its position is in the visit of the same name.
            let isReadable = (try? FractalFormula.start(parsing: custom.start)) != nil
            content.savedFormulas.append(SavedFormula(
                id: "custom", name: "My Formula", text: custom.readableText ?? custom.text,
                start: isReadable ? custom.start : "0", point: .zero
            ))
        }
        content.visits = (visits ?? []).compactMap { visit in
            Complex(visit.point).map {
                Content.Visit(
                    formulaID: FractalFormula.ID(savedName: visit.formula), c: $0,
                    mandelbrotView: view(visit.view), juliaView: view(visit.juliaView)
                )
            }
        }
        content.isJuliaLarge = isJuliaLarge ?? content.isJuliaLarge
        content.thumbnailCorner = smallPicture.flatMap(FractalCorner.init) ?? content.thumbnailCorner
        content.isThumbnailHidden = hidesSmallPicture ?? content.isThumbnailHidden
        if let palette, FractalPalette.areValid(palette.colors) {
            content.palette = FractalPalette(id: palette.id, name: palette.name, stops: palette.colors)
        }
        content.detail = detail ?? content.detail
        content.isGridShown = hasGrid ?? content.isGridShown
        return content
    }
}
