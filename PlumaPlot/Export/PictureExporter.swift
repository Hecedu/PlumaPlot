//
//  PictureExporter.swift
//  PlumaPlot
//

import ImageIO
import SwiftUI
import UniformTypeIdentifiers

nonisolated enum ExportError: LocalizedError {
    case noPicture, noModel

    var errorDescription: String? {
        switch self {
        case .noPicture: "The picture couldn’t be drawn."
        case .noModel: "There is no surface or solid in view."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .noPicture: "Try a smaller size."
        case .noModel: "Move or zoom the graph so that there is one in the cube, and export it again."
        }
    }
}

/// What a mode shows in the part that is in view, without anything to control it. Stays as it was when the
/// export began.
struct ExportScene {
    enum Content {
        case graph(functions: [PlottedFunction], viewport: GraphViewport)
        case space(
            functions: [PlottedFunction], viewport: SpaceViewport, isSurfaceGridShown: Bool,
            /// Where the cube is in the picture. Missing for the middle, as in the window.
            placement: GraphViewport? = nil
        )
        case fractal(set: FractalSet, viewport: GraphViewport, detail: Double, palette: FractalPalette)
    }

    var content: Content
    /// In points.
    let size: CGSize
    var isGridShown: Bool
    /// How a fractal is turned in the picture, if not as in the window.
    var turnedAngle: Double?

    var mode: AppMode {
        switch content {
        case .graph: .graph
        case .space: .space
        case .fractal: .fractal
        }
    }

    var choices: ExportChoices { ExportChoices(mode: mode, hasModel: !modelRequests.isEmpty) }

    func data(for options: ExportOptions) async throws -> Data {
        if options.format == .stl {
            return try await STLWriter.data(for: modelRequests)
        }
        let layout = options.layout(in: size)
        let scale = choices.hasSize(options.format) ? options.size.scale(for: layout) : 1
        let view = try await picture(scale: scale, colorScheme: options.colorScheme)
        try Task.checkCancellation()
        let renderer = ImageRenderer(
            content: view
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, options.colorScheme)
        )
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = scale
        renderer.isOpaque = true
        if options.format == .pdf { return try pdf(from: renderer) }
        // Rounded up if the scale isn't a whole number.
        let pixels = CGRect(origin: .zero, size: options.size.pixels(for: layout))
        guard let image = renderer.cgImage?.cropping(to: pixels) else { throw ExportError.noPicture }
        return try await Self.encode(image, as: options.format, scale: scale)
    }

    // MARK: Pictures

    private func picture(scale: Double, colorScheme: ColorScheme) async throws -> AnyView {
        switch content {
        case .graph(let functions, let viewport):
            return AnyView(GraphView(
                functions: functions, viewport: .constant(viewport), isGridShown: isGridShown,
                isInteractive: false
            ))
        case .space(let functions, let viewport, let isSurfaceGridShown, let placement):
            guard let pipelines = await SpacePipelines.load() else { throw ExportError.noPicture }
            var meshes: [PlottedFunction.ID: SpaceMesh] = [:]
            for function in functions where function.isVisible {
                let request = function.meshRequest(in: viewport.region, hasWalls: viewport.hasWalls)
                meshes[function.id] = await request?.meshInBackground()
                try Task.checkCancellation()
            }
            var view = SpaceGraphView(
                functions: functions, viewport: .constant(viewport),
                isGridShown: isGridShown, isSurfaceGridShown: isSurfaceGridShown, placement: placement,
                isInteractive: false
            )
            var environment = EnvironmentValues()
            environment.colorScheme = colorScheme
            let picture = view.picture(size: size, scale: scale, meshes: meshes, environment: environment)
            guard let image = SpaceRenderer(pipelines: pipelines).image(of: picture) else {
                throw ExportError.noPicture
            }
            view.stillPicture = image
            return AnyView(view)
        case .fractal(let set, let viewport, let detail, let palette):
            let request = FractalRequest(
                set: set, viewport: viewport, size: size, displayScale: scale,
                steps: FractalExplorer.steps(for: viewport, detail: detail), palette: palette
            )
            guard let image = await FractalRenderer.image(for: request, blockSize: 1) else {
                throw ExportError.noPicture
            }
            return AnyView(
                Image(decorative: image, scale: scale)
                    .resizable()
                    .overlay {
                        if isGridShown {
                            PlaneGrid(viewport: viewport, variableName: set.variableName)
                        }
                    }
            )
        }
    }

    /// For the functions in view that have triangles.
    private var modelRequests: [SpaceMeshRequest] {
        guard case .space(let functions, let viewport, _, _) = content else { return [] }
        return functions.filter { $0.isVisible && $0.isSurface }
            .compactMap { $0.meshRequest(in: viewport.region, hasWalls: viewport.hasWalls) }
    }

    // MARK: Files

    private func pdf(from renderer: ImageRenderer<some View>) throws -> Data {
        let data = NSMutableData()
        var frame = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &frame, nil) else {
            throw ExportError.noPicture
        }
        renderer.render { _, draw in
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    @concurrent private nonisolated static func encode(
        _ image: CGImage, as format: ExportFormat, scale: Double
    ) async throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, format.type.identifier as CFString, 1, nil
        ) else { throw ExportError.noPicture }
        // Other apps show it as large as it was on screen.
        let resolution = 72 * scale
        CGImageDestinationAddImage(destination, image, [
            kCGImagePropertyDPIWidth: resolution, kCGImagePropertyDPIHeight: resolution,
            kCGImageDestinationLossyCompressionQuality: 0.92,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ExportError.noPicture }
        return data as Data
    }
}
