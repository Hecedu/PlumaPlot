import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

nonisolated extension FractalSet {
    init(formula: String, start: Double = 0, c: Complex? = nil) throws {
        let rule = FractalRule(
            program: FractalProgram(try MathSyntax(parsingComplex: formula)),
            start: Complex(re: start, im: 0), bounds: CGRect(x: -2.2, y: -2, width: 4.4, height: 4)
        )
        self.init(rule: rule, c: c)
    }
}

nonisolated extension FractalExplorer {
    /// Shows a famous formula where it was left.
    mutating func choose(_ id: FractalFormula.ID) {
        if let formula = FractalFormula.famous.first(where: { $0.id == id }) { open(formula) }
    }
}

nonisolated extension FractalRequest {
    /// Shows the whole set, unless there is a center or a zoom. Takes as many steps as the zoom needs.
    init(
        _ set: FractalSet, at center: Complex? = nil, zoom: Double = 1, size: CGSize,
        displayScale: Double = 1, steps: Int? = nil, palette: FractalPalette = FractalPalette.all[0]
    ) {
        var viewport = set.home(in: size)
        viewport.zoom(by: zoom)
        if let center { viewport.center(on: center.point) }
        self.init(
            set: set, viewport: viewport, size: size, displayScale: displayScale,
            steps: steps ?? FractalExplorer.steps(for: viewport), palette: palette
        )
    }
}

nonisolated extension FractalPlace {
    /// Those of points spread evenly over a picture of it.
    func escapeTimes(columns: Int = 20, rows: Int = 20, in size: CGSize) -> [Double?] {
        let viewport = viewport(in: size), steps = FractalExplorer.steps(for: viewport)
        return (0..<columns * rows).map { index in
            let point = viewport.mathPoint(at: CGPoint(
                x: (Double(index % columns) + 0.5) / Double(columns) * size.width,
                y: (Double(index / columns) + 0.5) / Double(rows) * size.height
            ), in: size)
            return set.escapeTime(x: point.x, y: point.y, steps: steps)
        }
    }
}

nonisolated extension FractalExplorer {
    /// Grabs the point in the large picture, wherever it is, and moves it. Returns false without one.
    @discardableResult mutating func dragPoint(to location: CGPoint, in size: CGSize) -> Bool {
        guard grabPoint(at: viewport(in: size).screenPoint(of: c, in: size), in: size) else { return false }
        movePoint(to: location, in: size)
        return true
    }

    /// Returns what is in view then.
    @discardableResult mutating func changeViewport(
        in size: CGSize, _ change: (inout GraphViewport) -> Void
    ) -> GraphViewport {
        var viewport = viewport(in: size)
        change(&viewport)
        setViewport(viewport, in: size)
        return viewport
    }
}

nonisolated extension GraphViewport {
    func screenPoint(of number: Complex, in size: CGSize) -> CGPoint {
        screenPoint(x: number.re, y: number.im, in: size)
    }
}

nonisolated extension CGImage {
    func pixels() throws -> [UInt32] {
        let data = try #require(dataProvider?.data) as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
    }
}
