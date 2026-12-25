//
//  FractalRenderer.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// Everything a picture depends on.
nonisolated struct FractalRequest: Equatable {
    var set: FractalSet
    var viewport: GraphViewport
    var size: CGSize
    /// Pixels per point.
    var displayScale: Double
    /// How many steps to try before a point counts as inside.
    var steps: Int
    var palette: FractalPalette
}

/// The points to calculate for a picture, one in the middle of each block of pixels.
nonisolated struct FractalGrid {
    let columns: Int
    let rows: Int
    /// The corner of the picture.
    let left: Double
    let top: Double
    /// From one point to the next.
    let distance: Double

    /// `nil` if there is nothing to draw on.
    init?(_ request: FractalRequest, blockSize: Int) {
        let pointsPerBlock = Double(blockSize) / request.displayScale
        columns = Int((request.size.width / pointsPerBlock).rounded(.up))
        rows = Int((request.size.height / pointsPerBlock).rounded(.up))
        guard columns > 0, rows > 0 else { return nil }
        let viewport = request.viewport
        left = viewport.center.x - request.size.width / 2 / viewport.scale
        top = viewport.center.y + request.size.height / 2 / viewport.scale
        distance = pointsPerBlock / viewport.scale
    }

    /// Takes one 0xRRGGBB for each point, row by row.
    func image(pixels: Data) -> CGImage? {
        guard let provider = CGDataProvider(data: pixels as CFData),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: columns * 4, space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

/// Calculates pictures on the graphics chip as far as it is precise enough, and otherwise on the
/// processor.
nonisolated enum FractalRenderer {
    /// Calculates one point for each block of pixels, and returns a picture with a pixel for each.
    /// `nil` if the task is cancelled, or if there is nothing to draw on.
    @concurrent static func image(for request: FractalRequest, blockSize: Int) async -> CGImage? {
        if FractalShader.canDraw(request, blockSize: blockSize), let shader = FractalShader.ready {
            if let image = await shader.image(for: request, blockSize: blockSize) { return image }
            if Task.isCancelled { return nil }
        }
        return await processorImage(for: request, blockSize: blockSize)
    }

    /// Uses all cores but one, which is left for the interface.
    @concurrent static func processorImage(
        for request: FractalRequest, blockSize: Int
    ) async -> CGImage? {
        guard let grid = FractalGrid(request, blockSize: blockSize) else { return nil }
        let columns = grid.columns, rows = grid.rows

        // Rows take turns, as those through the set take much longer than others.
        let workerCount = max(1, ProcessInfo.processInfo.activeProcessorCount - 1)
        let pixels = await withTaskGroup(of: (worker: Int, pixels: [UInt32])?.self) { group in
            for worker in 0..<workerCount {
                group.addTask {
                    var pixels: [UInt32] = []
                    pixels.reserveCapacity((rows / workerCount + 1) * columns)
                    for row in stride(from: worker, to: rows, by: workerCount) {
                        if Task.isCancelled { return nil }
                        append(row: row, of: grid, for: request, to: &pixels)
                    }
                    return (worker, pixels)
                }
            }
            var picture = [UInt32](repeating: 0, count: columns * rows)
            for await result in group {
                guard let result else { return [UInt32]() }
                for (index, row) in stride(from: result.worker, to: rows, by: workerCount).enumerated() {
                    picture.replaceSubrange(
                        row * columns..<(row + 1) * columns,
                        with: result.pixels[index * columns..<(index + 1) * columns]
                    )
                }
            }
            return picture
        }
        guard !pixels.isEmpty, !Task.isCancelled else { return nil }
        return grid.image(pixels: pixels.withUnsafeBytes { Data($0) })
    }

    private static func append(
        row: Int, of grid: FractalGrid, for request: FractalRequest, to pixels: inout [UInt32]
    ) {
        let set = request.set, steps = request.steps
        let y = grid.top - (Double(row) + 0.5) * grid.distance
        // Reading the array for each pixel would have all cores wait for each other in builds without
        // optimization.
        request.palette.colors.withUnsafeBufferPointer { colors in
            var column = 0
            while column < grid.columns {
                let x = grid.left + (Double(column) + 0.5) * grid.distance
                if let time = set.escapeTime(x: x, y: y, steps: steps) {
                    pixels.append(colors[FractalPalette.index(at: time)])
                } else {
                    pixels.append(FractalPalette.inside)
                }
                column += 1
            }
        }
    }
}
