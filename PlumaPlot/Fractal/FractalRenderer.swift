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
    /// The top left of the picture, in the plane.
    let corner: CGPoint
    /// From one point to the next in a row and in a column.
    let across: CGVector
    let down: CGVector

    /// `nil` if there is nothing to draw on.
    init?(_ request: FractalRequest, blockSize: Int) {
        let pointsPerBlock = Double(blockSize) / request.displayScale
        columns = Int((request.size.width / pointsPerBlock).rounded(.up))
        rows = Int((request.size.height / pointsPerBlock).rounded(.up))
        guard columns > 0, rows > 0 else { return nil }
        let viewport = request.viewport
        corner = viewport.mathPoint(at: .zero, in: request.size)
        across = viewport.mathVector(CGVector(dx: pointsPerBlock, dy: 0))
        down = viewport.mathVector(CGVector(dx: 0, dy: pointsPerBlock))
    }

    func point(column: Int, row: Int) -> CGPoint {
        let column = Double(column) + 0.5, row = Double(row) + 0.5
        return CGPoint(
            x: corner.x + (column * across.dx + row * down.dx),
            y: corner.y + (column * across.dy + row * down.dy)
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
        let workerCount = backgroundWorkerCount
        let pixels = await withTaskGroup(of: (worker: Int, pixels: [UInt32])?.self) { group in
            for worker in 0..<workerCount {
                group.addTask {
                    var pixels: [UInt32] = []
                    pixels.reserveCapacity((rows / workerCount + 1) * columns)
                    for row in stride(from: worker, to: rows, by: workerCount) {
                        append(row: row, of: grid, for: request, to: &pixels)
                        // The row may be incomplete.
                        if Task.isCancelled { return nil }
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
        return .opaque(width: columns, height: rows, pixels: pixels.withUnsafeBytes { Data($0) })
    }

    /// Stops early if the task is cancelled.
    private static func append(
        row: Int, of grid: FractalGrid, for request: FractalRequest, to pixels: inout [UInt32]
    ) {
        let set = request.set, steps = request.steps
        // Reading the array for each pixel would have all cores wait for each other in builds without
        // optimization.
        request.palette.colors.withUnsafeBufferPointer { colors in
            var column = 0
            while column < grid.columns {
                // Zoomed in far, a whole row can take seconds.
                if column % 16 == 0, Task.isCancelled { return }
                let point = grid.point(column: column, row: row)
                if let escape = set.escape(x: point.x, y: point.y, steps: steps) {
                    pixels.append(colors[FractalPalette.index(at: escape)])
                } else {
                    pixels.append(FractalPalette.inside)
                }
                column += 1
            }
        }
    }
}
