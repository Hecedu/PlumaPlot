//
//  FractalLayers.swift
//  PlumaPlot
//

import CoreGraphics

/// A picture of a set, which can be moved and scaled along with the view.
nonisolated struct FractalLayer {
    let image: CGImage
    let request: FractalRequest
    /// How many pixels on screen, across and down, share one of the image.
    let blockSize: Int

    /// Where it belongs on a view, which may have moved since. If that has also turned, the frame has to be
    /// turned about its top left corner.
    func frame(on viewport: GraphViewport, in size: CGSize) -> CGRect {
        let old = request.viewport
        let corner = old.mathPoint(at: .zero, in: request.size)
        let pointsPerPixel = Double(blockSize) / request.displayScale * viewport.scale / old.scale
        return CGRect(
            origin: viewport.screenPoint(x: corner.x, y: corner.y, in: size),
            size: CGSize(
                width: Double(image.width) * pointsPerPixel,
                height: Double(image.height) * pointsPerPixel
            )
        )
    }

    /// In radians and clockwise.
    func turn(on viewport: GraphViewport) -> Double { request.viewport.angle - viewport.angle }
}

/// Pictures on top of each other. While the view moves, the sharp one no longer covers all of it, and
/// the others fill in around it.
nonisolated struct FractalLayers {
    /// Shows a lot more than the view, but only blurry shapes.
    private(set) var backdrop: FractalLayer?
    /// Shows a little more than the view.
    private(set) var rough: FractalLayer?
    private(set) var sharp: FractalLayer?

    static let backdropBlockSize = 16
    static let roughBlockSize = 4
    /// How many times as wide and high as the view they are.
    static let backdropWidening = 4.0
    static let roughWidening = 1.5

    private var all: [FractalLayer] { [backdrop, rough, sharp].compactMap(\.self) }

    var isEmpty: Bool { all.isEmpty }

    /// Replaces the one with the same sharpness, and removes those that don't fit in with it.
    mutating func add(_ layer: FractalLayer) {
        if !matches(layer.request) { self = FractalLayers() }
        switch layer.blockSize {
        case Self.backdropBlockSize: backdrop = layer
        case Self.roughBlockSize: rough = layer
        default: sharp = layer
        }
    }

    /// Whether a picture can be next to these. Not if it is of another set, or in other colors.
    func matches(_ request: FractalRequest) -> Bool {
        all.allSatisfy { $0.request.looksLike(request) }
    }

    /// Those to draw, from back to front.
    func visible(at viewport: GraphViewport) -> [FractalLayer] {
        all.filter { layer in
            let zoom = viewport.scale / layer.request.viewport.scale
            // Nothing to recognize otherwise.
            guard (0.001...1000).contains(zoom) else { return false }
            // From there on, the rough one has more detail.
            return layer.blockSize > 1 || rough == nil || zoom < Double(Self.roughBlockSize)
        }
    }

    /// Whether the view can keep moving for a while before the backdrop ends.
    func backdropHasRoom(for request: FractalRequest) -> Bool {
        guard let backdrop = backdrop?.request else { return false }
        let room = CGRect(origin: .zero, size: backdrop.size)
            .insetBy(dx: backdrop.size.width / 8, dy: backdrop.size.height / 8)
        return [-0.25, 1.25].allSatisfy { x in
            [-0.25, 1.25].allSatisfy { y in room.contains(backdrop.place(of: CGPoint(x: x, y: y), in: request)) }
        }
    }
}

nonisolated extension FractalRequest {
    /// The same, with more around it.
    func enlarged(by factor: Double) -> FractalRequest {
        var request = self
        request.size = CGSize(width: size.width * factor, height: size.height * factor)
        return request
    }

    /// Whether they show the same thing, perhaps in different places. The number of steps rises with
    /// the zoom, so it only counts in the same place.
    func looksLike(_ other: FractalRequest) -> Bool {
        set == other.set && palette.stops == other.palette.stops
            && (viewport != other.viewport || steps == other.steps)
    }

    /// Where a part of another picture is in this one, from 0 to 1 in each direction.
    func place(of part: CGPoint, in other: FractalRequest) -> CGPoint {
        let point = other.viewport.mathPoint(
            at: CGPoint(x: part.x * other.size.width, y: part.y * other.size.height), in: other.size
        )
        return viewport.screenPoint(x: point.x, y: point.y, in: size)
    }

    /// Whether a picture of it would fill most of the other, without being too blurry.
    func isStillUseful(for other: FractalRequest) -> Bool {
        let zoom = other.viewport.scale / viewport.scale
        guard looksLike(other), zoom < Double(FractalLayers.roughBlockSize) else { return false }
        // Counted in points spread over the other, as both can be turned.
        let frame = CGRect(origin: .zero, size: size), parts = (0..<20).map { (Double($0) + 0.5) / 20 }
        let points = parts.flatMap { x in parts.map { y in place(of: CGPoint(x: x, y: y), in: other) } }
        return Double(points.count(where: frame.contains)) >= 0.75 * Double(points.count)
    }
}
