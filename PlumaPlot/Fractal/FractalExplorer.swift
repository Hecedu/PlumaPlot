//
//  FractalExplorer.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// Which sets are shown, and how. One is large, to explore, and the other small.
nonisolated struct FractalExplorer {
    /// The point of the Mandelbrot set that the Julia set is for. Starts with one of the first two
    /// described, by Fatou in 1906: his (z + z²) / 2 is the same as z² + 3/16, moved and scaled. The
    /// other, z² + 2, is all dust, and outside of the Mandelbrot set.
    var c = Complex(re: 3.0 / 16, im: 0)
    /// Where the point was before the last click.
    private var pointBeforePlacing: Complex?
    /// From where the point was grabbed to its middle, so that it doesn't jump.
    private var grabOffset = CGSize.zero
    private(set) var isJuliaLarge = false
    /// Where the small set is, or the button that shows it again.
    var thumbnailCorner = FractalCorner.bottomLeft
    var isThumbnailHidden = false
    var palette = FractalPalette.all[0]
    /// Multiplies the number of steps.
    var detail = 1.0
    static let detailRange = 1.0...10

    /// Missing until moved or zoomed. Until then, all of the set is shown at any size.
    private var mandelbrotViewport: GraphViewport?
    private var juliaViewport: GraphViewport?
    /// The part of the Mandelbrot set that was picked last, until it is left.
    private var visitedPart: FractalPlace.ID?
    /// Missing unless a zoom is on its way.
    private var glide: Glide?
    /// How often the large picture went somewhere else at once, rather than by moving or zooming.
    private(set) var jumpCount = 0

    var largeSet: FractalSet { isJuliaLarge ? .julia(c: c) : .mandelbrot }
    var smallSet: FractalSet { isJuliaLarge ? .mandelbrot : .julia(c: c) }

    // MARK: Position

    /// Shows all of the large set.
    func home(in size: CGSize) -> GraphViewport { largeSet.home(in: size) }

    /// The visible part of the large set.
    func viewport(in size: CGSize) -> GraphViewport {
        (isJuliaLarge ? juliaViewport : mandelbrotViewport) ?? home(in: size)
    }

    /// Takes over from a glide.
    mutating func setViewport(_ viewport: GraphViewport, in size: CGSize) {
        glide = nil
        let moved = viewport == home(in: size) ? nil : viewport
        if isJuliaLarge {
            juliaViewport = moved
        } else {
            mandelbrotViewport = moved
            visitedPart = nil
        }
    }

    /// Goes back to all of the large set.
    mutating func goHome(in size: CGSize) {
        setViewport(home(in: size), in: size)
        jumpCount += 1
    }

    // MARK: Gliding

    private struct Glide {
        /// The scale to end at.
        var goal: Double
        /// What is there on screen stays there.
        var anchor: CGPoint
    }

    /// In seconds. How long it takes to come almost three times as close to the goal.
    private static let glideTime = 0.04
    /// Too close to the goal to see a difference.
    private static let glideTolerance = 0.002

    var isGliding: Bool { glide != nil }

    /// Zooms by a step that would be a visible jump. It can glide there, which takes `advanceGlide`.
    /// Further steps in the meantime add to it.
    mutating func zoom(by factor: Double, around anchor: CGPoint, in size: CGSize, glides: Bool) {
        var viewport = viewport(in: size)
        let start = viewport.scale
        viewport.zoom(by: (glide?.goal ?? start) / start * factor, around: anchor, in: size)
        guard glides else {
            setViewport(viewport, in: size)
            return
        }
        glide = viewport.scale == start ? nil : Glide(goal: viewport.scale, anchor: anchor)
    }

    /// Fast at first, and slower towards the end.
    mutating func advanceGlide(by seconds: Double, in size: CGSize) {
        guard let glide else { return }
        var viewport = viewport(in: size)
        let rest = glide.goal / viewport.scale
        let isDone = abs(log(rest)) < Self.glideTolerance
        let factor = isDone ? rest : pow(rest, 1 - exp(-seconds / Self.glideTime))
        viewport.zoom(by: factor, around: glide.anchor, in: size)
        setViewport(viewport, in: size)
        if !isDone { self.glide = glide }
    }

    // MARK: Detail

    /// How many steps to try before a point counts as inside. Details further in take more of them.
    func steps(for viewport: GraphViewport) -> Int {
        Int((Double(Self.steps(for: viewport)) * detail).rounded())
    }

    /// Without extra detail.
    static func steps(for viewport: GraphViewport) -> Int {
        Int((200 + 80 * log2(max(1, viewport.scale / 200))).rounded())
    }

    // MARK: Point

    /// Moves the point to where the Mandelbrot set was clicked.
    mutating func placePoint(at location: CGPoint, in size: CGSize) {
        pointBeforePlacing = nil
        guard !isJuliaLarge else { return }
        pointBeforePlacing = c
        pick(location, on: viewport(in: size), in: size)
    }

    /// Takes back the last click, which turned out to be the first of a double-click.
    mutating func undoPlacing() {
        guard let pointBeforePlacing else { return }
        c = pointBeforePlacing
        self.pointBeforePlacing = nil
    }

    private mutating func pick(_ location: CGPoint, on viewport: GraphViewport, in size: CGSize) {
        let point = viewport.mathPoint(at: location, in: size)
        // The decimals that make a difference on screen.
        let precision = pow(10, max(4, log10(viewport.scale).rounded(.up)))
        c = Complex(
            re: (point.x * precision).rounded() / precision,
            im: (point.y * precision).rounded() / precision
        )
    }

    // MARK: Moving the point

    /// How far from its middle the point can be grabbed. A little more than its ring.
    private static let grabDistance = 10.0

    /// What the large or the small picture shows, if that is the Mandelbrot set.
    private func mandelbrotViewport(in size: CGSize, isSmall: Bool) -> GraphViewport? {
        if isSmall { return isJuliaLarge ? FractalSet.mandelbrot.home(in: size) : nil }
        return isJuliaLarge ? nil : viewport(in: size)
    }

    func isOnPoint(_ location: CGPoint, in size: CGSize, isSmall: Bool = false) -> Bool {
        guard let viewport = mandelbrotViewport(in: size, isSmall: isSmall) else { return false }
        let mark = viewport.screenPoint(x: c.re, y: c.im, in: size)
        return hypot(mark.x - location.x, mark.y - location.y) <= Self.grabDistance
    }

    /// Returns whether the point is there to be moved.
    mutating func grabPoint(at location: CGPoint, in size: CGSize, isSmall: Bool = false) -> Bool {
        guard isOnPoint(location, in: size, isSmall: isSmall),
              let viewport = mandelbrotViewport(in: size, isSmall: isSmall) else { return false }
        let mark = viewport.screenPoint(x: c.re, y: c.im, in: size)
        grabOffset = CGSize(width: mark.x - location.x, height: mark.y - location.y)
        // Not a click that a double-click would take back.
        pointBeforePlacing = nil
        return true
    }

    /// Moves the grabbed point along with the pointer.
    mutating func movePoint(to location: CGPoint, in size: CGSize, isSmall: Bool = false) {
        guard let viewport = mandelbrotViewport(in: size, isSmall: isSmall) else { return }
        let mark = CGPoint(x: location.x + grabOffset.width, y: location.y + grabOffset.height)
        pick(mark, on: viewport, in: size)
    }

    /// Moves the point by a round number, which is a few pixels on screen at any zoom.
    mutating func stepPoint(
        _ part: WritableKeyPath<Complex, Double>, by count: Double, in size: CGSize
    ) {
        let step = pow(10, log10(5 / viewport(in: size).scale).rounded(.down))
        var value = c[keyPath: part] + count * step
        // Drops digits that only come from adding. Large numbers don't have that many decimals.
        if abs(value) < 8 { value = (value * 1e15).rounded() / 1e15 }
        c[keyPath: part] = value
    }

    /// Makes the small set the large one.
    mutating func swap() {
        glide = nil
        isJuliaLarge.toggle()
    }

    // MARK: Places

    mutating func visit(_ place: FractalPlace, in size: CGSize) {
        if case .julia(let c) = place.set { self.c = c }
        isJuliaLarge = place.set != .mandelbrot
        setViewport(place.viewport(in: size), in: size)
        if place.part != nil { visitedPart = place.id }
        jumpCount += 1
    }

    /// Whether the large picture is still as it was when picking the place.
    func isShowing(_ place: FractalPlace, in size: CGSize) -> Bool {
        guard largeSet == place.set else { return false }
        return place.part == nil ? viewport(in: size) == home(in: size) : visitedPart == place.id
    }
}

/// Somewhere worth a look.
nonisolated struct FractalPlace: Identifiable {
    /// A part of the plane, as wide as the view.
    struct Part {
        let center: Complex
        let width: Double
    }

    let name: String
    let set: FractalSet
    /// Missing to show the whole set.
    var part: Part?

    var id: String { name }

    func viewport(in size: CGSize) -> GraphViewport {
        var viewport = set.home(in: size)
        if let part {
            let center = CGPoint(x: part.center.re, y: part.center.im)
            viewport.show(center: center, width: part.width, in: size)
        }
        return viewport
    }

    static let mandelbrot = [
        FractalPlace(name: "Whole Set", set: .mandelbrot),
        part("Seahorse Valley", -0.745, 0.11, width: 0.03),
        part("Elephant Valley", 0.28, 0.0085, width: 0.03),
        part("Triple Spiral", -0.088, 0.654, width: 0.02),
        part("Mini Mandelbrot", -1.76, 0, width: 0.12),
        part("Deep Spiral", -0.743643887037151, 0.131825904205330, width: 1e-9),
    ]

    static let julia = [
        // The one shown at first.
        julia("Fatou 1906", 3.0 / 16, 0),
        julia("Rabbit", -0.123, 0.745),
        julia("Dendrite", 0, 1),
        julia("San Marco", -0.75, 0),
        julia("Siegel Disk", -0.390541, -0.586788),
        julia("Galaxies", -0.8, 0.156),
    ]

    private static func part(
        _ name: String, _ re: Double, _ im: Double, width: Double
    ) -> FractalPlace {
        FractalPlace(
            name: name, set: .mandelbrot, part: Part(center: Complex(re: re, im: im), width: width)
        )
    }

    private static func julia(_ name: String, _ re: Double, _ im: Double) -> FractalPlace {
        FractalPlace(name: name, set: .julia(c: Complex(re: re, im: im)))
    }
}
