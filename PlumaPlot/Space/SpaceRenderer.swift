//
//  SpaceRenderer.swift
//  PlumaPlot
//

import CoreGraphics
import Metal
import simd
import Synchronization

/// Everything that is drawn in space. Numbers and names go on top of it.
struct SpacePicture {
    /// How a row looks.
    struct Item {
        var mesh: SpaceMesh?
        /// Drawn as they are.
        var points: [SpacePoint] = []
        var ends: [SpaceCurveEnd] = []
        /// The axes with lines for round values on the surface.
        var lineAxes: Set<SpaceAxis> = []
        /// Which variables of the surface have lines.
        var lineInputs: (first: Bool, second: Bool) = (false, false)
        var color: SIMD4<Float>
        var thickness: Double
        var lineStyle: LineStyle
    }

    var projection: SpaceProjection
    /// With the part behind the sidebar.
    var size: CGSize
    /// Pixels per point.
    var displayScale: Double
    var items: [Item] = []
    /// Drawn thicker than others, such as where two surfaces meet. In units of the cube.
    var highlights: [[SpacePoint]] = []
    var isGridShown = true
    /// Whether surfaces have the lines of `lineAxes` and `lineInputs`.
    var isSurfaceGridShown = true
    var background: SIMD4<Float>
    /// The color of text, for the grid.
    var foreground: SIMD4<Float>
    /// For the grid.
    var hasIncreasedContrast = false
}

extension SpacePicture.Item {
    /// Lines are where the inputs of a function have round values, or for all axes on other surfaces.
    init(
        statement: SpaceStatement?, mesh: SpaceMesh?, points: [SpacePoint] = [], color: SIMD4<Float>,
        thickness: Double, lineStyle: LineStyle
    ) {
        self.init(
            mesh: mesh, points: points, color: color, thickness: thickness, lineStyle: lineStyle
        )
        switch statement {
        case .function(let function): lineAxes = [function.inputAxes.first, function.inputAxes.second]
        case .cylindrical:
            lineAxes = [.z]
            lineInputs = (true, false)
        case .spherical, .surface: lineInputs = (true, true)
        case .equation, .inequality: lineAxes = Set(SpaceAxis.allCases)
        case .curve(let curve): ends = curve.ends
        case .points, nil: break
        }
    }
}

/// The compiled shaders.
nonisolated final class SpacePipelines: Sendable {
    static let sampleCount = 4
    static let pixelFormat = MTLPixelFormat.bgra8Unorm
    static let depthFormat = MTLPixelFormat.depth32Float

    private static let loaded = Mutex<SpacePipelines?>(nil)
    /// Compiling can take a second the first time.
    private static let loading = Task.detached(priority: .userInitiated) {
        let pipelines = SpacePipelines()
        loaded.withLock { $0 = pipelines }
        return pipelines
    }

    /// `nil` until they are loaded, or if this Mac can't use them.
    static var ready: SpacePipelines? { loaded.withLock { $0 } }
    static func load() async -> SpacePipelines? { await loading.value }

    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let surface: any MTLRenderPipelineState
    let solid: any MTLRenderPipelineState
    let line: any MTLRenderPipelineState
    /// Hides what is behind.
    let opaqueDepth: any MTLDepthStencilState
    /// Only is hidden itself.
    let translucentDepth: any MTLDepthStencilState

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: SpaceShaderSource.source, options: nil)
        else { return nil }
        func pipeline(_ name: String, blends: Bool) -> (any MTLRenderPipelineState)? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: name + "Vertex")
            descriptor.fragmentFunction = library.makeFunction(name: name + "Fragment")
            descriptor.rasterSampleCount = Self.sampleCount
            descriptor.depthAttachmentPixelFormat = Self.depthFormat
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = Self.pixelFormat
            if blends {
                // Colors are multiplied with their opacity already.
                color.isBlendingEnabled = true
                color.sourceRGBBlendFactor = .one
                color.sourceAlphaBlendFactor = .one
                color.destinationRGBBlendFactor = .oneMinusSourceAlpha
                color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        func depth(isWritten: Bool) -> (any MTLDepthStencilState)? {
            let descriptor = MTLDepthStencilDescriptor()
            descriptor.depthCompareFunction = .lessEqual
            descriptor.isDepthWriteEnabled = isWritten
            return device.makeDepthStencilState(descriptor: descriptor)
        }
        guard let surface = pipeline("surface", blends: false), let solid = pipeline("surface", blends: true),
              let line = pipeline("line", blends: true), let opaque = depth(isWritten: true),
              let translucent = depth(isWritten: false) else { return nil }
        self.device = device
        self.queue = queue
        self.surface = surface
        self.solid = solid
        self.line = line
        opaqueDepth = opaque
        translucentDepth = translucent
    }
}

/// Draws pictures of space on the graphics chip.
final class SpaceRenderer {
    let pipelines: SpacePipelines
    /// What is on the graphics chip already, for the meshes of the last picture.
    private var loadedMeshes: [ObjectIdentifier: LoadedMesh] = [:]
    /// The colors before they are averaged for smooth edges, and the depths.
    private var targets: (color: any MTLTexture, depth: any MTLTexture)?

    init(pipelines: SpacePipelines) { self.pipelines = pipelines }

    private struct LoadedMesh {
        /// Keeps it, so its identifier isn't used again.
        let mesh: SpaceMesh
        let vertices: (any MTLBuffer)?
        let indices: (any MTLBuffer)?
        let segments: (any MTLBuffer)?
        let segmentCount: Int
    }

    // MARK: Layouts of the shader

    private struct Frame {
        var matrix: simd_float4x4
        var viewer: SIMD4<Float>
        var right: SIMD3<Float>
        var up: SIMD3<Float>
        var size: SIMD2<Float>
        var scale: Float
    }

    /// From the cube of a mesh to the one of the picture.
    private struct Move {
        var shift = SIMD3<Float>.zero
        var zoom: Float = 1

        init() {}

        init(from old: SpaceRegion, to new: SpaceRegion) {
            guard old != new else { return }
            shift = SIMD3<Float>((old.center - new.center) / new.radius)
            zoom = Float(old.radius / new.radius)
        }
    }

    private struct Surface {
        var move: Move
        var color: SIMD4<Float>
        var lineColor: SIMD4<Float>
        var lineStart: SIMD3<Float>
        var lineSpacing: Float
        var lineAxes: SIMD3<Float>
        var lineInputs: SIMD2<Float>
        var lineWidth: Float
        var lineStyle: Int32
        var isSolid: Int32
        var offset = SIMD2<Float>.zero
    }

    private struct Segment {
        var start: SIMD3<Float>
        var end: SIMD3<Float>
        var startLength: Float
        var endLength: Float

        /// - Parameter startLength: How long the line is until there. Only matters if it has gaps.
        init(from start: SpacePoint, to end: SpacePoint, startLength: Double = 0) {
            self.start = SIMD3<Float>(start)
            self.end = SIMD3<Float>(end)
            self.startLength = Float(startLength)
            endLength = Float(startLength + distance(start, end))
        }
    }

    private struct Line {
        var move = Move()
        var color: SIMD4<Float>
        var fill = SIMD4<Float>.zero
        var radius: Float
        var ring: Float = 0
        var style: Int32 = 0
        var lift: Float = 0
    }

    // MARK: Drawing

    /// Draws into a texture with the pixels of the picture.
    func draw(_ picture: SpacePicture, to texture: any MTLTexture, with commands: any MTLCommandBuffer) {
        guard let (color, depth) = targets(like: texture) else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].resolveTexture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        let background = SIMD4<Double>(picture.background)
        pass.colorAttachments[0].clearColor = MTLClearColor(
            red: background.x, green: background.y, blue: background.z, alpha: 1
        )
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }

        let projection = picture.projection, scale = picture.displayScale
        var frame = Frame(
            matrix: projection.matrix(for: picture.size), viewer: SIMD4<Float>(projection.viewerPlace),
            right: SIMD3<Float>(projection.direction.right), up: SIMD3<Float>(projection.direction.up),
            size: SIMD2(Float(texture.width), Float(texture.height)), scale: Float(projection.scale * scale)
        )
        encoder.setVertexBytes(&frame, length: MemoryLayout<Frame>.stride, index: 1)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<Frame>.stride, index: 1)

        loadMeshes(of: picture)
        if picture.isGridShown { drawGrid(of: picture, with: encoder) }
        let surfaces = picture.items.filter { $0.mesh?.indices.isEmpty == false }
        for item in surfaces where item.mesh?.isSolid == false { drawSurface(item, of: picture, with: encoder) }
        for item in picture.items { drawLines(of: item, in: picture, with: encoder) }
        for line in picture.highlights {
            draw(
                Self.segments(along: line),
                as: Line(color: picture.foreground, radius: Float(1.75 * scale), lift: 0.012), with: encoder
            )
        }
        // Those further back first, as they show through the others.
        let solids = surfaces.filter { $0.mesh?.isSolid == true }.map { item in
            (item: item, closeness: item.mesh.map { closeness(of: $0, in: projection) } ?? 0)
        }
        for solid in solids.sorted(by: { $0.closeness < $1.closeness }) {
            drawSurface(solid.item, of: picture, with: encoder)
        }
        encoder.endEncoding()
    }

    /// The same as on screen, as an image.
    func image(of picture: SpacePicture) -> CGImage? {
        let size = picture.size.pixels(at: picture.displayScale)
        let width = Int(size.width), height = Int(size.height)
        guard width > 0, height > 0 else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: SpacePipelines.pixelFormat, width: width, height: height, mipmapped: false
        )
        descriptor.usage = .renderTarget
        descriptor.storageMode = .private
        guard let texture = pipelines.device.makeTexture(descriptor: descriptor),
              let pixels = pipelines.device.makeBuffer(length: width * height * 4),
              let commands = pipelines.queue.makeCommandBuffer() else { return nil }
        draw(picture, to: texture, with: commands)
        guard let copy = commands.makeBlitCommandEncoder() else { return nil }
        copy.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
            sourceSize: MTLSize(width: width, height: height, depth: 1), to: pixels, destinationOffset: 0,
            destinationBytesPerRow: width * 4, destinationBytesPerImage: width * height * 4
        )
        copy.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }
        return .opaque(
            width: width, height: height, pixels: Data(bytes: pixels.contents(), count: pixels.length)
        )
    }

    private func targets(like texture: any MTLTexture) -> (color: any MTLTexture, depth: any MTLTexture)? {
        if let targets, targets.color.width == texture.width, targets.color.height == texture.height {
            return targets
        }
        func target(_ format: MTLPixelFormat) -> (any MTLTexture)? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: texture.width, height: texture.height, mipmapped: false
            )
            descriptor.textureType = .type2DMultisample
            descriptor.sampleCount = SpacePipelines.sampleCount
            descriptor.usage = .renderTarget
            // Only needed while drawing.
            descriptor.storageMode = pipelines.device.supportsFamily(.apple1) ? .memoryless : .private
            return pipelines.device.makeTexture(descriptor: descriptor)
        }
        guard let color = target(SpacePipelines.pixelFormat), let depth = target(SpacePipelines.depthFormat)
        else { return nil }
        targets = (color, depth)
        return targets
    }

    // MARK: Meshes

    private func loadMeshes(of picture: SpacePicture) {
        let meshes = picture.items.compactMap(\.mesh)
        let shown = Set(meshes.map { ObjectIdentifier($0) })
        loadedMeshes = loadedMeshes.filter { shown.contains($0.key) }
        for mesh in meshes where loadedMeshes[ObjectIdentifier(mesh)] == nil {
            let segments = mesh.lines.flatMap { Self.segments(along: $0.map(\.point)) }
            loadedMeshes[ObjectIdentifier(mesh)] = LoadedMesh(
                mesh: mesh, vertices: buffer(mesh.vertices), indices: buffer(mesh.indices),
                segments: buffer(segments), segmentCount: segments.count
            )
        }
    }

    private func buffer<Element>(_ values: [Element]) -> (any MTLBuffer)? {
        guard !values.isEmpty else { return nil }
        return values.withUnsafeBytes { bytes in
            pipelines.device.makeBuffer(bytes: bytes.baseAddress!, length: bytes.count)
        }
    }

    private static func segments(along line: [SpacePoint]) -> [Segment] {
        var total = 0.0
        return zip(line, line.dropFirst()).map { start, end in
            defer { total += distance(start, end) }
            return Segment(from: start, to: end, startLength: total)
        }
    }

    /// How close the middle of a mesh is to the viewer.
    private func closeness(of mesh: SpaceMesh, in projection: SpaceProjection) -> Double {
        let step = max(1, mesh.vertices.count / 500)
        var sum = SIMD3<Float>.zero, count = 0
        for index in stride(from: 0, to: mesh.vertices.count, by: step) {
            sum += mesh.vertices[index].position
            count += 1
        }
        return dot(SpacePoint(sum) / Double(max(1, count)), projection.direction.towardsViewer)
    }

    private func drawSurface(
        _ item: SpacePicture.Item, of picture: SpacePicture, with encoder: any MTLRenderCommandEncoder
    ) {
        guard let mesh = item.mesh, let loaded = loadedMeshes[ObjectIdentifier(mesh)],
              let vertices = loaded.vertices, let indices = loaded.indices else { return }
        let region = picture.projection.region
        let grid = SpaceGrid(projection: picture.projection)
        // Fewer in each direction where there are three.
        let spacing = item.lineAxes.count == 3 ? grid.spacing.major : grid.surfaceSpacing
        // Dark lines on light surfaces, and the other way around.
        let isDark = (picture.background.x + picture.background.y + picture.background.z) / 3 < 0.5
        let shade = isDark ? SIMD4<Float>(1, 1, 1, 1) : SIMD4(0, 0, 0, 1)
        var lineColor = item.color + 0.55 * (shade - item.color)
        lineColor.w = 0.9
        let hasLines = picture.isSurfaceGridShown
        var surface = Surface(
            move: Move(from: mesh.region, to: region), color: item.color, lineColor: lineColor,
            lineStart: SIMD3<Float>(SpacePoint { axis in
                // Whole numbers of it, but close to the cube, where numbers are precise.
                ((region.center[axis] / spacing).rounded() * spacing - region.center[axis]) / region.radius
            }),
            lineSpacing: Float(spacing / region.radius),
            lineAxes: SIMD3<Float>(SpacePoint { hasLines && item.lineAxes.contains($0) ? 1 : 0 }),
            lineInputs: SIMD2(
                hasLines && item.lineInputs.first ? 1 : 0, hasLines && item.lineInputs.second ? 1 : 0
            ),
            lineWidth: Float(item.thickness / 2 * picture.displayScale),
            lineStyle: item.lineStyle.shaderValue, isSolid: mesh.isSolid ? 1 : 0
        )
        func drawTriangles() {
            encoder.setVertexBytes(&surface, length: MemoryLayout<Surface>.stride, index: 2)
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: mesh.indices.count, indexType: .uint32, indexBuffer: indices,
                indexBufferOffset: 0
            )
        }
        encoder.setRenderPipelineState(mesh.isSolid ? pipelines.solid : pipelines.surface)
        encoder.setDepthStencilState(mesh.isSolid ? pipelines.translucentDepth : pipelines.opaqueDepth)
        encoder.setVertexBuffer(vertices, offset: 0, index: 0)
        encoder.setFragmentBytes(&surface, length: MemoryLayout<Surface>.stride, index: 2)
        drawTriangles()
        // Without perspective, a surface can be seen exactly from its edge, where triangles have no width. Their
        // outlines still do, and are behind the surface everywhere else.
        guard picture.projection.isOrthographic, !mesh.isSolid else { return }
        encoder.setTriangleFillMode(.lines)
        encoder.setDepthBias(8, slopeScale: 4, clamp: 0.01)
        // They are one pixel wide, so this makes them about as wide as a thin curve.
        let reach = Float(0.4 * picture.displayScale)
        let offsets: [SIMD2<Float>] = [
            .zero, SIMD2(-reach, -reach), SIMD2(-reach, reach), SIMD2(reach, -reach), SIMD2(reach, reach),
        ]
        for offset in offsets {
            surface.offset = offset
            drawTriangles()
        }
        encoder.setTriangleFillMode(.fill)
        encoder.setDepthBias(0, slopeScale: 0, clamp: 0)
    }

    // MARK: Lines and points

    private func drawLines(
        of item: SpacePicture.Item, in picture: SpacePicture, with encoder: any MTLRenderCommandEncoder
    ) {
        let scale = picture.displayScale, region = picture.projection.region
        if let mesh = item.mesh, let loaded = loadedMeshes[ObjectIdentifier(mesh)] {
            let move = Move(from: mesh.region, to: region)
            if let segments = loaded.segments {
                draw(segments, count: loaded.segmentCount, as: Line(
                    move: move, color: item.color, radius: Float(item.thickness / 2 * scale),
                    style: item.lineStyle.shaderValue, lift: 0.004
                ), with: encoder)
            }
            // As large as those of the 2D graph.
            draw(
                mesh.dots.map { Segment(from: $0, to: $0) },
                as: Line(move: move, color: item.color, radius: Float((item.thickness + 1.5) * scale), lift: 0.01),
                with: encoder
            )
        }
        let ends = item.ends + item.points.map { SpaceCurveEnd(point: $0, isIncluded: true) }
        // Filled ones last, as hollow ones of another part may be in the same place.
        for isIncluded in [false, true] {
            draw(
                ends.filter { $0.isIncluded == isIncluded }.map { region.unit($0.point) }
                    .map { Segment(from: $0, to: $0) },
                as: Line(
                    color: item.color, fill: picture.background,
                    radius: Float((1.5 * item.thickness + 2) * scale),
                    ring: isIncluded ? 0 : Float(item.thickness * scale), lift: isIncluded ? 0.013 : 0.012
                ),
                with: encoder
            )
        }
    }

    private func draw(
        _ segments: [Segment], as line: Line, isOpaque: Bool = true, with encoder: any MTLRenderCommandEncoder
    ) {
        guard let buffer = buffer(segments) else { return }
        draw(buffer, count: segments.count, as: line, isOpaque: isOpaque, with: encoder)
    }

    private func draw(
        _ segments: any MTLBuffer, count: Int, as line: Line, isOpaque: Bool = true,
        with encoder: any MTLRenderCommandEncoder
    ) {
        var line = line
        encoder.setRenderPipelineState(pipelines.line)
        encoder.setDepthStencilState(isOpaque ? pipelines.opaqueDepth : pipelines.translucentDepth)
        encoder.setVertexBuffer(segments, offset: 0, index: 0)
        encoder.setVertexBytes(&line, length: MemoryLayout<Line>.stride, index: 2)
        encoder.setFragmentBytes(&line, length: MemoryLayout<Line>.stride, index: 2)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
    }

    private func drawGrid(of picture: SpacePicture, with encoder: any MTLRenderCommandEncoder) {
        let grid = SpaceGrid(projection: picture.projection)
        // As strong as on the 2D graph, but seen at an angle.
        let contrast: Float = picture.hasIncreasedContrast ? 2.2 : 1
        for (lines, opacity) in [(grid.minorLines, Float(0.07)), (grid.majorLines, 0.17), (grid.axes, 0.55)] {
            var color = picture.foreground
            color.w *= min(1, opacity * contrast)
            draw(
                lines.map { Segment(from: $0.start, to: $0.end) },
                as: Line(color: color, radius: Float(0.5 * picture.displayScale)), isOpaque: false, with: encoder
            )
        }
    }
}

private extension LineStyle {
    var shaderValue: Int32 {
        switch self {
        case .solid: 0
        case .dashed: 1
        case .dotted: 2
        }
    }
}
