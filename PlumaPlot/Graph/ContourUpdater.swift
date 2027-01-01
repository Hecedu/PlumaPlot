//
//  ContourUpdater.swift
//  PlumaPlot
//

import CoreGraphics

/// Finds contours in the background.
final class ContourUpdater: BackgroundUpdater<ContourFinder, Contour> {
    private let cache: ContourCache

    init(cache: ContourCache = .shared) {
        self.cache = cache
        super.init { $0.contour() }
    }

    override func known(by finder: ContourFinder) -> Contour? { cache.known(by: finder) }
    override func keep(_ contour: Contour, of finder: ContourFinder) { cache.keep(contour, of: finder) }
}

extension ContourUpdater.Found {
    /// From the view it was found for to the same place in another one.
    func transform(to viewport: GraphViewport, size: CGSize) -> CGAffineTransform {
        guard viewport != request.viewport || size != request.size else { return .identity }
        let corner = request.viewport.mathPoint(at: .zero, in: request.size)
        let place = viewport.screenPoint(x: corner.x, y: corner.y, in: size)
        let zoom = viewport.scale / request.viewport.scale
        return CGAffineTransform(a: zoom, b: 0, c: 0, d: zoom, tx: place.x, ty: place.y)
    }
}
