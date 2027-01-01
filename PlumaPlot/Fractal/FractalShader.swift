//
//  FractalShader.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation
import Metal
import Synchronization

/// Calculates pictures on the graphics chip. It does the same as `FractalSet.escape`, which has
/// the explanations, for any formula, and is many times faster, but not precise enough to zoom in all
/// the way.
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
    /// The same for formulas with functions, which lose more digits.
    private static let smallestFunctionDistance = 1e-10
    /// Numbers beyond get too large for single precision.
    private static let largestValue = 1e6
    /// The most steps to take at once. The rest of the screen has to wait for them, and they can't be
    /// cancelled.
    private static let stepsAtOnce = 250_000_000

    /// Whether it is precise enough for a picture.
    static func canDraw(_ request: FractalRequest, blockSize: Int) -> Bool {
        var values = Complex(request.viewport.center).numbers + (request.set.c?.numbers ?? [])
        var smallestDistance = smallestDistance
        if let program = request.set.rule.program {
            guard program.fitsSinglePrecision else { return false }
            if !program.isBasic { smallestDistance = smallestFunctionDistance }
            values += request.set.rule.start.numbers
            for case .constant(let value) in program.steps { values += value.numbers }
        }
        return Double(blockSize) / (request.displayScale * request.viewport.scale) >= smallestDistance
            && values.allSatisfy { abs($0) <= largestValue }
            && request.steps <= Int(Int32.max)
    }

    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    /// For z² + c.
    private let classicPipeline: any MTLComputePipelineState
    private let programs = Mutex(Programs())

    /// The formulas used last. Typing makes a new one with each letter.
    private struct Programs {
        var pipelines: [FractalProgram: Task<(any MTLComputePipelineState)?, Never>] = [:]
        /// The one used last is at the end.
        var order: [FractalProgram] = []
    }

    private static let largestProgramCount = 16

    /// How many formulas are kept.
    var programCount: Int { programs.withLock { $0.pipelines.count } }

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              // For pictures of any size.
              device.supportsFamily(.apple4) || device.supportsFamily(.mac2),
              let queue = device.makeCommandQueue(),
              let pipeline = Self.compile(FractalShaderSource.classic, on: device) else {
            return nil
        }
        self.device = device
        self.queue = queue
        classicPipeline = pipeline
    }

    private static func compile(
        _ source: String, on device: any MTLDevice
    ) -> (any MTLComputePipelineState)? {
        let options = MTLCompileOptions()
        // Others would optimize away the second half of the numbers.
        options.mathMode = .safe
        guard let library = try? device.makeLibrary(source: source, options: options),
              let function = library.makeFunction(name: "fractal") else { return nil }
        return try? device.makeComputePipelineState(function: function)
    }

    /// Only compiles each formula once, which takes about as long as a picture.
    private func pipeline(for program: FractalProgram?) async -> (any MTLComputePipelineState)? {
        guard let program else { return classicPipeline }
        let task = programs.withLock { programs in
            programs.order.removeAll { $0 == program }
            programs.order.append(program)
            if let task = programs.pipelines[program] { return task }
            let task = Task.detached(priority: .userInitiated) { [device] in
                Self.compile(FractalShaderSource.source(for: program), on: device)
            }
            programs.pipelines[program] = task
            if programs.order.count > Self.largestProgramCount {
                programs.pipelines[programs.order.removeFirst()] = nil
            }
            return task
        }
        return await task.value
    }

    /// Of a rule, compared to z² + c. Functions take about 5 to 14 times as long as all of that.
    private static func cost(of program: FractalProgram?) -> Int {
        let steps = program?.steps.reduce(0) { $0 + ($1.isBasic ? 1 : 16) } ?? 2
        return max(1, steps / 2)
    }

    /// Like `FractalRenderer.image`. Also `nil` if something goes wrong.
    @concurrent func image(for request: FractalRequest, blockSize: Int) async -> CGImage? {
        let rule = request.set.rule, c = request.set.c ?? .zero
        guard let grid = FractalGrid(request, blockSize: blockSize),
              let pipeline = await pipeline(for: rule.program),
              let pixels = device.makeBuffer(length: grid.columns * grid.rows * 4),
              let colors = device.makeBuffer(
                bytes: request.palette.colors, length: request.palette.colors.count * 4
              ) else { return nil }

        var parameters = Parameters(
            left: Self.halves(grid.corner.x), top: Self.halves(grid.corner.y),
            acrossRe: Self.halves(grid.across.dx), acrossIm: Self.halves(grid.across.dy),
            downRe: Self.halves(grid.down.dx), downIm: Self.halves(grid.down.dy),
            cRe: Self.halves(c.re), cIm: Self.halves(c.im),
            startRe: Self.halves(rule.start.re), startIm: Self.halves(rule.start.im),
            isJulia: request.set.c == nil ? 0 : 1, steps: Int32(request.steps),
            columns: Int32(grid.columns), firstRow: 0
        )

        let costOfRow = grid.columns * max(1, request.steps) * Self.cost(of: rule.program)
        let rowsAtOnce = max(1, Self.stepsAtOnce / costOfRow)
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
        return .opaque(
            width: grid.columns, height: grid.rows,
            pixels: Data(bytes: pixels.contents(), count: pixels.length)
        )
    }

    /// Splits a number into one in single precision and what is missing from it.
    static func halves(_ value: Double) -> SIMD2<Float> {
        let high = Float(value)
        return SIMD2(high, Float(value - Double(high)))
    }

    /// Has the same layout in the shader.
    private struct Parameters {
        var left, top, acrossRe, acrossIm, downRe, downIm, cRe, cIm, startRe, startIm: SIMD2<Float>
        var isJulia, steps, columns, firstRow: Int32
    }
}
