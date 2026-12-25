//
//  FractalShader.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation
import Metal
import Synchronization

/// Calculates pictures on the graphics chip. It does the same as `FractalSet.escapeTime`, which has
/// the explanations, and is many times faster, but not precise enough to zoom in all the way.
nonisolated final class FractalShader: Sendable {
    private static let loaded = Mutex<FractalShader?>(nil)
    /// Compiles the shader, which can take a second the first time.
    private static let loading = Task.detached(priority: .userInitiated) {
        let shader = FractalShader()
        loaded.withLock { $0 = shader }
        return shader
    }

    /// `nil` until it is loaded, or if this Mac can't use it. Asking starts loading it.
    static var ready: FractalShader? {
        _ = loading
        return loaded.withLock { $0 }
    }

    static func load() async -> FractalShader? { await loading.value }

    /// Neighboring points closer than this are left to the processor. The numbers here are good for
    /// about 14 digits, some of which get lost along the way.
    private static let smallestDistance = 4e-13
    /// Numbers beyond get too large for single precision.
    private static let largestValue = 1e6
    /// The most steps to take at once. The rest of the screen has to wait for them, and they can't be
    /// cancelled.
    private static let stepsAtOnce = 250_000_000

    /// Whether it is precise enough for a picture.
    static func canDraw(_ request: FractalRequest, blockSize: Int) -> Bool {
        let viewport = request.viewport
        var values = [viewport.center.x, viewport.center.y]
        if case .julia(let c) = request.set { values += [c.re, c.im] }
        return Double(blockSize) / (request.displayScale * viewport.scale) >= smallestDistance
            && values.allSatisfy { abs($0) <= largestValue }
            && request.steps <= Int(Int32.max)
    }

    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let pipeline: any MTLComputePipelineState

    private init?() {
        let options = MTLCompileOptions()
        // Others would optimize away the second half of the numbers.
        options.mathMode = .safe
        guard let device = MTLCreateSystemDefaultDevice(),
              // For pictures of any size.
              device.supportsFamily(.apple4) || device.supportsFamily(.mac2),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.source, options: options),
              let function = library.makeFunction(name: "fractal"),
              let pipeline = try? device.makeComputePipelineState(function: function) else {
            return nil
        }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }

    /// Like `FractalRenderer.image`. Also `nil` if something goes wrong.
    @concurrent func image(for request: FractalRequest, blockSize: Int) async -> CGImage? {
        guard let grid = FractalGrid(request, blockSize: blockSize),
              let pixels = device.makeBuffer(length: grid.columns * grid.rows * 4),
              let colors = device.makeBuffer(
                bytes: request.palette.colors, length: request.palette.colors.count * 4
              ) else { return nil }

        var parameters = Parameters(
            left: Self.halves(grid.left), top: Self.halves(grid.top),
            distance: Self.halves(grid.distance), cRe: .zero, cIm: .zero, isJulia: 0,
            steps: Int32(request.steps), columns: Int32(grid.columns), firstRow: 0
        )
        if case .julia(let c) = request.set {
            parameters.isJulia = 1
            parameters.cRe = Self.halves(c.re)
            parameters.cIm = Self.halves(c.im)
        }

        let rowsAtOnce = max(1, Self.stepsAtOnce / (grid.columns * max(1, request.steps)))
        for firstRow in stride(from: 0, to: grid.rows, by: rowsAtOnce) {
            guard !Task.isCancelled, let commands = queue.makeCommandBuffer(),
                  let encoder = commands.makeComputeCommandEncoder() else { return nil }
            parameters.firstRow = Int32(firstRow)
            encoder.setComputePipelineState(pipeline)
            encoder.setBuffer(pixels, offset: 0, index: 0)
            encoder.setBytes(&parameters, length: MemoryLayout<Parameters>.stride, index: 1)
            encoder.setBuffer(colors, offset: 0, index: 2)
            let width = pipeline.threadExecutionWidth
            encoder.dispatchThreads(
                MTLSize(width: grid.columns, height: min(rowsAtOnce, grid.rows - firstRow), depth: 1),
                threadsPerThreadgroup: MTLSize(
                    width: width, height: pipeline.maxTotalThreadsPerThreadgroup / width, depth: 1
                )
            )
            encoder.endEncoding()
            let isDone = await withCheckedContinuation { continuation in
                commands.addCompletedHandler { continuation.resume(returning: $0.status == .completed) }
                commands.commit()
            }
            guard isDone else { return nil }
        }
        guard !Task.isCancelled else { return nil }
        return grid.image(pixels: Data(bytes: pixels.contents(), count: pixels.length))
    }

    /// Splits a number into one in single precision and what is missing from it.
    private static func halves(_ value: Double) -> SIMD2<Float> {
        let high = Float(value)
        return SIMD2(high, Float(value - Double(high)))
    }

    /// Has the same layout in the shader.
    private struct Parameters {
        var left: SIMD2<Float>
        var top: SIMD2<Float>
        var distance: SIMD2<Float>
        var cRe: SIMD2<Float>
        var cIm: SIMD2<Float>
        var isJulia: Int32
        var steps: Int32
        var columns: Int32
        var firstRow: Int32
    }

    /// Not in a file of its own, which could only be built with Xcode's separate Metal toolchain.
    private static let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct Parameters {
            float2 left, top, distance, cRe, cIm;
            int isJulia, steps, columns, firstRow;
        };

        // A number is the sum of two, the second of which is what the first had to round off.

        inline float2 sum(float2 a, float2 b) {
            float high = a.x + b.x;
            float rest = high - a.x;
            float low = (a.x - (high - rest)) + (b.x - rest) + a.y + b.y;
            float result = high + low;
            return float2(result, low - (result - high));
        }

        inline float2 product(float2 a, float2 b) {
            float high = a.x * b.x;
            float low = fma(a.x, b.x, -high) + a.x * b.y + a.y * b.x;
            float result = high + low;
            return float2(result, low - (result - high));
        }

        // Leaves out points at the edge, which are too close for single precision.
        inline bool isInLargestParts(float x, float y) {
            float ySquared = y * y;
            if ((x + 1) * (x + 1) + ySquared <= 0.0625f - 1e-5f) { return true; }
            float q = (x - 0.25f) * (x - 0.25f) + ySquared;
            return q < 4 && q * (q + (x - 0.25f)) <= 0.25f * ySquared - 1e-5f;
        }

        kernel void fractal(
            device uint *pixels [[buffer(0)]],
            constant Parameters &parameters [[buffer(1)]],
            device const uint *colors [[buffer(2)]],
            uint2 position [[thread_position_in_grid]]
        ) {
            int row = int(position.y) + parameters.firstRow;
            float2 re = sum(
                parameters.left, product(float2(float(position.x) + 0.5f, 0), parameters.distance)
            );
            float2 im = sum(
                parameters.top, -product(float2(float(row) + 0.5f, 0), parameters.distance)
            );
            float2 cRe = parameters.isJulia ? parameters.cRe : re;
            float2 cIm = parameters.isJulia ? parameters.cIm : im;

            uint color = 0;
            float2 earlierRe = re, earlierIm = im;
            int nextCheckpoint = 8;
            int steps = !parameters.isJulia && isInLargestParts(re.x, im.x) ? 0 : parameters.steps;
            for (int step = 0; step < steps; step++) {
                float2 reSquared = product(re, re), imSquared = product(im, im);
                float distanceSquared = reSquared.x + imSquared.x;
                if (distanceSquared > 65536) {
                    float time = max(0.0f, float(step) + 1 - log2(log2(distanceSquared) / 16));
                    // Like FractalPalette.index.
                    color = colors[int((sqrt(time + 4) - 2) * 0.2f * 2048) & 2047];
                    break;
                }
                im = sum(2 * product(re, im), cIm);
                re = sum(sum(reSquared, -imSquared), cRe);
                if (all(re == earlierRe) && all(im == earlierIm)) { break; }
                if (step == nextCheckpoint) {
                    earlierRe = re;
                    earlierIm = im;
                    nextCheckpoint *= 2;
                }
            }
            pixels[row * parameters.columns + int(position.x)] = color;
        }
        """
}
