import AppKit
import PDFKit
import SwiftUI
import simd
import Testing
import UniformTypeIdentifiers
@testable import PlumaPlot

/// Files as they are written, without the panel, which the system draws on its own.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct ExportTests {
    private nonisolated static let size = CGSize(width: 400, height: 300)

    private func graph(_ texts: [String], isGridShown: Bool = true) -> ExportScene {
        ExportScene(
            content: .graph(functions: functions(texts), viewport: GraphViewport()), size: Self.size,
            isGridShown: isGridShown
        )
    }

    private func space(_ texts: [String], size: CGSize = Self.size) -> ExportScene {
        ExportScene(content: .space(
            functions: functions(texts, dimensions: .three), viewport: SpaceViewport(),
            isSurfaceGridShown: true
        ), size: size, isGridShown: true)
    }

    private func fractal(isGridShown: Bool = false, angle: Double = 0) -> ExportScene {
        let explorer = FractalExplorer()
        var viewport = explorer.viewport(in: Self.size)
        viewport.turn(to: angle)
        return ExportScene(content: .fractal(
            set: explorer.largeSet, viewport: viewport, detail: explorer.detail,
            palette: explorer.palette
        ), size: Self.size, isGridShown: isGridShown)
    }

    /// Kept in the results of the tests, to look at them.
    private func file(_ scene: ExportScene, _ options: ExportOptions, name: String = #function) async throws -> Data {
        let data = try await scene.data(for: options)
        let name = "\(name.prefix { $0 != "(" })-\(options.format)-\(options.isDark ? "dark" : "light")"
        Attachment.record(data, named: "\(name).\(options.format.type.preferredFilenameExtension ?? "")")
        return data
    }

    private func bitmap(_ data: Data) throws -> NSBitmapImageRep { try #require(NSBitmapImageRep(data: data)) }

    /// From 0 to 1, at a part of the width and height from the top left.
    private func color(_ bitmap: NSBitmapImageRep, _ x: Double, _ y: Double) throws -> SIMD3<Double> {
        let color = try #require(bitmap.colorAt(
            x: Int(x * Double(bitmap.pixelsWide - 1)), y: Int(y * Double(bitmap.pixelsHigh - 1))
        )?.usingColorSpace(.sRGB))
        return SIMD3(color.redComponent, color.greenComponent, color.blueComponent)
    }

    private func colorCount(_ bitmap: NSBitmapImageRep) throws -> Int {
        var colors: Set<SIMD3<Double>> = []
        for x in 0..<60 {
            for y in 0..<60 { colors.insert(try color(bitmap, Double(x) / 59, Double(y) / 59)) }
        }
        return colors.count
    }

    /// - Parameter corner: A part of the width and height without anything in it.
    private func expectAppearance(
        of scene: ExportScene, isDark: Bool, corner: (x: Double, y: Double), colorsAbove count: Int,
        name: String = #function
    ) async throws {
        let bitmap = try bitmap(try await file(scene, ExportOptions(isDark: isDark), name: name))
        let color = try color(bitmap, corner.x, corner.y)
        #expect(isDark ? color.max() < 0.3 : color.min() > 0.9, "\(color)")
        #expect(try colorCount(bitmap) > count)
    }

    // MARK: Pictures

    @Test(arguments: ExportSize.allCases) func picturesHaveTheirSize(size: ExportSize) async throws {
        for scene in [graph(["x^2"]), space(["z = x"]), fractal()] {
            let bitmap = try bitmap(try await scene.data(for: ExportOptions(format: .png, size: size)))
            #expect(bitmap.pixelsWide == 400 * size.rawValue && bitmap.pixelsHigh == 300 * size.rawValue)
            // As large as on screen when it is opened.
            #expect(abs(bitmap.size.width - 400) < 1)
        }
    }

    @Test(arguments: [false, true]) func graphHasItsAppearance(isDark: Bool) async throws {
        let scene = graph(["x^2 - 2", "x^2 + y^2 < 4", "y = sin(3x)"])
        try await expectAppearance(of: scene, isDark: isDark, corner: (0.013, 0.017), colorsAbove: 10)
    }

    /// The whole area, not only its outline, is there without waiting for it.
    @Test func inequalitiesAreShaded() async throws {
        let bitmap = try bitmap(try await graph(["y < 100"], isGridShown: false).data(for: ExportOptions()))
        #expect(try color(bitmap, 0.3, 0.3) != SIMD3(1, 1, 1))
        #expect(try colorCount(try self.bitmap(
            try await graph([], isGridShown: false).data(for: ExportOptions())
        )) == 1)
    }

    @Test(arguments: [false, true]) func spaceHasItsAppearance(isDark: Bool) async throws {
        let scene = space(["z = sin(x) cos(y)", "x^2 + y^2 + z^2 < 9"])
        try await expectAppearance(of: scene, isDark: isDark, corner: (0.005, 0.005), colorsAbove: 30)
    }

    @Test func fractalIsLikeOnScreen() async throws {
        let bitmap = try bitmap(try await file(fractal(), ExportOptions(format: .png)))
        // The middle of the set is black.
        let explorer = FractalExplorer(), viewport = explorer.viewport(in: Self.size)
        let point = viewport.screenPoint(x: -0.2, y: 0, in: Self.size)
        #expect(try color(bitmap, point.x / 400, point.y / 300) == .zero)
        #expect(try colorCount(bitmap) > 50)
        let grid = try await file(fractal(isGridShown: true), ExportOptions(format: .jpeg))
        #expect(NSBitmapImageRep(data: grid)?.pixelsWide == 800)
        #expect(grid.starts(with: [0xFF, 0xD8]))
    }

    @Test func pdfHasTextAndLines() async throws {
        let document = try #require(PDFDocument(data: try await file(
            graph(["x^2 - 2", "x^2 + y^2 < 4"]), ExportOptions(format: .pdf)
        )))
        #expect(document.pageCount == 1)
        let page = try #require(document.page(at: 0))
        #expect(page.bounds(for: .mediaBox).size == Self.size)
        #expect(page.string?.contains("2") == true, "\(page.string ?? "")")
        // No picture in it.
        var resources: CGPDFDictionaryRef?, objects: CGPDFDictionaryRef?
        let dictionary = try #require(page.pageRef?.dictionary)
        #expect(CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources))
        if let resources, CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects {
            var imageCount = 0
            CGPDFDictionaryApplyBlock(objects, { _, object, info in
                var stream: CGPDFStreamRef?, name: UnsafePointer<CChar>?
                if CGPDFObjectGetValue(object, .stream, &stream), let stream,
                   let dictionary = CGPDFStreamGetDictionary(stream),
                   CGPDFDictionaryGetName(dictionary, "Subtype", &name), let name,
                   String(cString: name) == "Image" {
                    info?.assumingMemoryBound(to: Int.self).pointee += 1
                }
                return true
            }, &imageCount)
            #expect(imageCount == 0)
        }
    }

    @Test func pdfOfSpaceHasItsLabels() async throws {
        let document = try #require(PDFDocument(data: try await file(
            space(["z = x y / 4"]), ExportOptions(format: .pdf)
        )))
        let text = try #require(document.page(at: 0)?.string)
        #expect(["x", "y", "z"].allSatisfy(text.contains), "\(text)")
    }

    // MARK: Choices

    @Test func formatsFitTheMode() {
        #expect(graph([]).choices.formats == [.png, .pdf])
        #expect(fractal().choices.formats == [.png, .jpeg])
        #expect(space(["z = x"]).choices.formats.contains(.stl))
        // Nothing to print.
        #expect(!space(["(cos(t), sin(t), t)", "(1, 2, 3)"]).choices.formats.contains(.stl))
        var hidden = PlottedFunction("z = x", dimensions: .three)
        hidden.isVisible = false
        #expect(!ExportScene(content: .space(
            functions: [hidden], viewport: SpaceViewport(), isSurfaceGridShown: false
        ), size: Self.size, isGridShown: true).choices.formats.contains(.stl))
    }

    @Test func largePicturesHaveALimit() {
        let layout = ExportOptions().layout(in: CGSize(width: 3000, height: 1500))
        #expect(ExportSize.medium.pixels(for: layout) == CGSize(width: 6000, height: 3000))
        #expect(ExportSize.large.pixels(for: layout) == CGSize(width: 8192, height: 4096))
    }

    /// Only set up, never shown.
    @Test func panelAsksForTheName() {
        let panel = ExportPanel.makePanel(name: "Waves", format: .stl)
        #expect(panel.allowedContentTypes == [.stl] && panel.nameFieldStringValue.hasPrefix("Waves"))
        #expect(UTType.stl.preferredFilenameExtension == "stl")
    }

    // MARK: Shapes

    /// To the pixel, as some websites want, also if there is no whole number of pixels per point.
    @Test(arguments: PictureShape.allCases.filter { $0 != .window }) func filesHaveTheirShape(
        shape: PictureShape
    ) async throws {
        var options = ExportOptions(shape: shape, customPixels: CGSize(width: 1001, height: 703))
        // Not as many pixels to wait for.
        if [.tablet, .laptop, .desktop, .a4, .letter].contains(shape) { options.size = .small }
        for scene in [graph(["x^2"]), space(["z = x"]), fractal()] {
            let model = ExportModel(scene: scene, options: options)
            let bitmap = try bitmap(try await model.framedScene.data(for: model.options))
            let pixels = options.size.pixels(for: model.framing.layout)
            #expect(bitmap.pixelsWide == Int(pixels.width) && bitmap.pixelsHigh == Int(pixels.height))
            // Nothing is missing at the far edges.
            #expect(bitmap.colorAt(x: bitmap.pixelsWide - 1, y: bitmap.pixelsHigh - 1)?.alphaComponent == 1)
        }
    }

    /// The part of the picture that differs from its corner, from 0 to 1 along each side.
    private func drawnPart(of bitmap: NSBitmapImageRep) throws -> CGRect {
        let background = try color(bitmap, 0, 0)
        var box = CGRect.null
        for x in 0...200 {
            for y in 0...200 {
                let (x, y) = (Double(x) / 200, Double(y) / 200)
                let difference = abs(try color(bitmap, x, y) - background)
                if difference.max() > 0.1 { box = box.union(CGRect(x: x, y: y, width: 0, height: 0)) }
            }
        }
        return box
    }

    /// A disk of a graph and the cube of the 3D graph go where they are aligned.
    @Test func plotsAreWhereTheyWereAligned() async throws {
        for (scene, kind) in [
            (graph(["(x - 1)^2 + y^2 < 1"], isGridShown: false), PictureSubject.Kind.plots), (space([]), .cube),
        ] {
            let model = ExportModel(scene: scene, options: ExportOptions(shape: .phone))
            model.subjectKind = kind
            model.margin = 0.1
            model.vertical = .bottom
            let data = try await file(model.framedScene, model.options, name: "\(kind)Bottom()")
            var part = try drawnPart(of: try bitmap(data))
            // The buttons at the bottom cover 12 percent.
            #expect(abs(part.maxY - 0.88) < 0.05 && abs(part.midX - 0.5) < 0.06, "\(part)")
            model.zoom(by: 0.5)
            model.vertical = .top
            model.horizontal = .right
            part = try drawnPart(of: try bitmap(try await model.framedScene.data(for: model.options)))
            #expect(abs(part.minY - 0.27) < 0.05 && abs(part.maxX - 0.9) < 0.08, "\(part)")
        }
    }

    /// Exporting without choosing anything still gives what is on screen.
    @Test func pictureStartsAsInWindow() async throws {
        for scene in [graph(["x^2 - 2", "x^2 + y^2 < 4"]), space(["z = x y / 4"]), fractal(), fractal(angle: 0.5)] {
            let model = ExportModel(scene: scene)
            let framed = try bitmap(try await model.framedScene.data(for: model.options))
            let plain = try bitmap(try await scene.data(for: model.options))
            #expect(framed.pixelsWide == plain.pixelsWide && framed.pixelsHigh == plain.pixelsHigh)
            for x in 0..<40 {
                for y in 0..<40 {
                    let difference = abs(
                        try color(framed, Double(x) / 39, Double(y) / 39)
                            - color(plain, Double(x) / 39, Double(y) / 39)
                    )
                    #expect(difference.max() < 0.02, "\(scene.mode) \(x) \(y)")
                }
            }
        }
    }

    /// Aligned along the sides of the picture, not along the axes.
    @Test(arguments: [0.5, .pi / 2, -2]) func turnedSetFitsThePicture(angle: Double) throws {
        let model = ExportModel(scene: fractal(angle: angle), options: ExportOptions(shape: .phone))
        model.subjectKind = .wholeSet
        model.margin = 0
        guard case .fractal(let set, let viewport, _, _) = model.framedScene.content else {
            Issue.record("Another mode")
            return
        }
        #expect(abs(viewport.angle - angle) < 1e-12)
        let bounds = set.bounds, size = model.framedScene.size
        let corners = [
            (bounds.minX, bounds.minY), (bounds.maxX, bounds.minY), (bounds.minX, bounds.maxY),
            (bounds.maxX, bounds.maxY),
        ].map { viewport.screenPoint(x: $0, y: $1, in: size) }
        let left = corners.map(\.x).min() ?? 0, right = corners.map(\.x).max() ?? 0
        #expect(abs(left) < 1e-6 && abs(right - size.width) < 1e-6)
        #expect(corners.allSatisfy { $0.y >= 0 && $0.y <= size.height })
        model.vertical = .top
        model.drag(by: CGSize(width: 0, height: 40), snappingWithin: 0)
        guard case .fractal(_, let moved, _, _) = model.framedScene.content else { return }
        let before = viewport.mathPoint(at: .zero, in: size)
        #expect(abs(moved.screenPoint(x: before.x, y: before.y, in: size).x) < 1e-6)
    }

    // MARK: Writing

    @Test func exportsAreWritten() async throws {
        let url = URL.temporary("png")
        defer { try? FileManager.default.removeItem(at: url) }
        let exporter = WindowExporter()
        await exporter.write(graph(["x"]), to: url, options: ExportOptions())
        #expect(exporter.error == nil && !exporter.isProgressShown)
        #expect(try Data(contentsOf: url).count > 1000)

        let missing = URL.temporary("missing").appending(path: "x.png")
        await exporter.write(graph(["x"]), to: missing, options: ExportOptions())
        #expect(exporter.error != nil && !exporter.isProgressShown)
        exporter.error = nil
        // Nowhere near the cube.
        await exporter.write(space(["z = 100"]), to: url, options: ExportOptions(format: .stl))
        #expect(exporter.error as? ExportError == .noModel)
    }

    @Test(.enabled(if: HiddenWindows.areWanted)) func panelCanBeCanceled() async throws {
        let window = NSWindow(size: Self.size)
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        let exporter = WindowExporter(), count = HiddenWindows.preventedPanelCount
        let sheetCount = HiddenWindows.preventedExportSheetCount
        // Goes on to the panel once, which is canceled and leads back to the sheet.
        HiddenWindows.acceptedExportSheetCount = 1
        exporter.export(graph(["x"]), name: "Graph", isDark: false, in: window)
        // Only one at a time.
        #expect(exporter.isBusy)
        exporter.export(graph(["x"]), name: "Graph", isDark: false, in: window)
        try await updateWindows(for: .milliseconds(300))
        #expect(!exporter.isBusy && exporter.error == nil)
        #expect(HiddenWindows.preventedPanelCount == count + 1)
        #expect(HiddenWindows.preventedExportSheetCount == sheetCount + 2)
    }

    /// As large as the limit allows, on a large screen.
    @Test func largestPicturesAreDrawn() async throws {
        let scene = space(["z = sin(x) cos(y)"], size: CGSize(width: 2560, height: 1440))
        let bitmap = try bitmap(try await scene.data(for: ExportOptions(size: .large)))
        #expect(bitmap.pixelsWide == 8192 && bitmap.pixelsHigh == 4608)
        #expect(try colorCount(bitmap) > 30)
    }

    @Test func canceledExportsLeaveNothing() async throws {
        let url = URL.temporary("png")
        let exporter = WindowExporter(), scene = space(["x^2 + y^2 + z^2 < 9"])
        let task = Task { await exporter.write(scene, to: url, options: ExportOptions(format: .stl)) }
        task.cancel()
        await task.value
        #expect(exporter.error == nil && !FileManager.default.fileExists(atPath: url.path))
    }
}
