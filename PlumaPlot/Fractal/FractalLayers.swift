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

    /// Where it belongs on a view, which may have moved since.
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
        if !match(layer.request) { self = FractalLayers() }
        switch layer.blockSize {
        case Self.backdropBlockSize: backdrop = layer
        case Self.roughBlockSize: rough = layer
        default: sharp = layer
        }
    }

    /// Whether a picture can be next to these. Not if it is of another set, or in other colors.
    func match(_ request: FractalRequest) -> Bool {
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
        guard let backdrop else { return false }
        let size = request.size
        let frame = backdrop.frame(on: request.viewport, in: size)
        return frame.insetBy(dx: frame.width / 8, dy: frame.height / 8)
            .contains(CGRect(origin: .zero, size: size).insetBy(dx: -size.width / 4, dy: -size.height / 4))
    }
}

nonisolated extension FractalRequest {
    /// The same, with more around it.
    func widened(by factor: Double) -> FractalRequest {
        var request = self
        request.size = CGSize(width: size.width * factor, height: size.height * factor)
        return request
    }

    /// Whether they show the same thing, perhaps in different places. The number of steps rises with
    /// the zoom, so it only counts in the same place.
    func looksLike(_ other: FractalRequest) -> Bool {
        set == other.set && palette == other.palette
            && (viewport != other.viewport || steps == other.steps)
    }
}
