//
//  PictureFraming.swift
//  PlumaPlot
//

import CoreGraphics

/// Something in a picture to align, on a plane whose y axis goes up. That is the plane of a graph or a fractal,
/// or for the 3D graph the plane of the screen in units of the cube, whose middle is the origin.
nonisolated struct PictureSubject: Equatable {
    enum Kind {
        /// What the window shows.
        case view
        /// The box around all curves and points.
        case plots
        /// Only a point.
        case origin
        case cube
        /// All of a fractal.
        case wholeSet

        var title: String {
            switch self {
            case .view: "View in Window"
            case .plots: "Plots"
            case .origin: "Origin"
            case .cube: "Cube"
            case .wholeSet: "Whole Set"
            }
        }
    }

    let kind: Kind
    var center = CGPoint.zero
    var size = CGSize.zero
    /// Around it at any zoom, in points. For the numbers next to the cube.
    var padding = 0.0

    var isPoint: Bool { size.width <= 0 && size.height <= 0 }
}

/// Where the plane is in a picture. What was aligned stays aligned when the picture gets other sides or the
/// subject changes, until it is moved by hand.
nonisolated struct PictureFraming: Equatable {
    // The numbers are parts of the way across the picture, from the left and from the top.
    enum Horizontal: Double { case left = 0, center = 0.5, right = 1 }
    enum Vertical: Double { case top = 0, center = 0.5, bottom = 1 }
    enum Fit {
        /// All of the subject is in the picture.
        case whole
        /// The subject leaves no space around it.
        case filled
    }

    /// Where something snapped to while dragging, from the top left of the picture.
    struct Snap: Equatable {
        var x: Double?
        var y: Double?
    }

    static let marginRange = 0.0...0.25
    /// Parts of the width and height where the middle of something looks good.
    static let thirds = [1.0 / 3, 2.0 / 3]

    private(set) var layout: PictureLayout
    private(set) var subjects: [PictureSubject]
    private(set) var subjectKind = PictureSubject.Kind.view
    /// Missing after moving it by hand.
    private(set) var horizontal: Horizontal? = .center
    private(set) var vertical: Vertical? = .center
    /// Missing after zooming by hand.
    private(set) var fit: Fit? = .whole
    /// Around the subject, as a part of the shorter side.
    private(set) var margin = 0.08
    /// The center of the picture, and points per unit.
    private(set) var viewport: GraphViewport

    /// Whether it is aligned to the edges of the picture, without a margin. Stays when zooming by hand, so that
    /// nothing jumps.
    private var isFilled = false
    /// The last zoom by hand, and the picture it was for.
    private var handZoom: (scale: Double, size: CGSize)

    /// Leaves out `isFilled` and `handZoom`, which only matter once something else is chosen.
    static func == (first: Self, second: Self) -> Bool {
        first.layout == second.layout && first.subjects == second.subjects
            && first.subjectKind == second.subjectKind && first.fit == second.fit
            && first.horizontal == second.horizontal && first.vertical == second.vertical
            && first.margin == second.margin && first.viewport == second.viewport
    }

    /// - Parameter subjects: Has to have the view.
    /// - Parameter viewport: Only for the limits of its zoom.
    init(layout: PictureLayout, subjects: [PictureSubject], viewport: GraphViewport) {
        self.layout = layout
        self.subjects = subjects
        self.viewport = viewport
        handZoom = (viewport.scale, layout.size)
        update()
    }

    var size: CGSize { layout.size }

    var subject: PictureSubject {
        subjects.first { $0.kind == subjectKind } ?? PictureSubject(kind: subjectKind)
    }

    /// The view already has the space around it that it should have.
    var hasMargin: Bool { subjectKind != .view && !isFilled }

    /// The part of the picture that the subject is aligned in.
    var area: CGRect {
        let whole = CGRect(origin: .zero, size: size)
        guard hasMargin else { return whole }
        let margin = margin * min(size.width, size.height)
        let top = max(margin, layout.coveredTop), bottom = max(margin, layout.coveredBottom)
        return CGRect(
            x: margin, y: top, width: max(1, size.width - 2 * margin), height: max(1, size.height - top - bottom)
        )
    }

    /// Beyond how the picture starts. Then it stays aligned when zooming or turning at the pointer.
    private var isAlignedOnPurpose: Bool { subjectKind != .view && horizontal != nil && vertical != nil }

    // MARK: Aligning

    mutating func select(_ kind: PictureSubject.Kind) {
        guard subjects.contains(where: { $0.kind == kind }) else { return }
        subjectKind = kind
        horizontal = horizontal ?? .center
        vertical = vertical ?? .center
        if subject.isPoint {
            // Any zoom fits it.
            keepZoom()
            isFilled = false
        } else if fit == nil {
            fit = .whole
            isFilled = false
        }
        update()
    }

    mutating func align(_ alignment: Horizontal) {
        horizontal = alignment
        update()
    }

    mutating func align(_ alignment: Vertical) {
        vertical = alignment
        update()
    }

    mutating func zoom(to fit: Fit) {
        guard !subject.isPoint else { return }
        self.fit = fit
        isFilled = fit == .filled
        horizontal = horizontal ?? .center
        vertical = vertical ?? .center
        update()
    }

    mutating func setMargin(_ margin: Double) {
        self.margin = margin.clamped(to: Self.marginRange)
        update()
    }

    /// Everything that was in the window.
    mutating func reset() {
        (subjectKind, horizontal, vertical, fit, isFilled) = (.view, .center, .center, .whole, false)
        update()
    }

    // MARK: Changes from outside

    mutating func change(to layout: PictureLayout) {
        self.layout = layout
        update()
    }

    /// Such as when the cube turns.
    mutating func change(to subjects: [PictureSubject]) {
        self.subjects = subjects
        update()
    }

    /// The plane has turned, and the picture is somewhere else on it. What is aligned stays aligned. By hand, that is
    /// only what was aligned on purpose.
    mutating func turn(to subjects: [PictureSubject], center: CGPoint, isByHand: Bool) {
        self.subjects = subjects
        viewport.center(on: center)
        if isByHand, !isAlignedOnPurpose {
            keepZoom()
            (horizontal, vertical) = (nil, nil)
        } else {
            update()
        }
    }

    // MARK: By hand

    /// Zooms with a button. What is aligned stays aligned, and else the middle of the picture stays.
    mutating func zoom(by factor: Double) {
        viewport.zoom(by: factor)
        keepZoom()
        update()
    }

    /// Zooms at the pointer like in the window, unless something was aligned on purpose.
    mutating func zoom(by factor: Double, around anchor: CGPoint) {
        guard !isAlignedOnPurpose else { return zoom(by: factor) }
        viewport.zoom(by: factor, around: anchor, in: size)
        keepZoom()
        (horizontal, vertical) = (nil, nil)
    }

    private mutating func keepZoom() {
        fit = nil
        handZoom = (viewport.scale, size)
    }

    /// Moves it by a step. The other axis stays aligned.
    mutating func nudge(by distance: CGSize) {
        if distance.width != 0 { horizontal = nil }
        if distance.height != 0 { vertical = nil }
        viewport.pan(by: distance)
    }

    /// Follows the mouse from where dragging started, and snaps to alignments and thirds that are close.
    ///
    /// - Parameter distance: How close they have to be, in points of the picture. Zero to never snap.
    mutating func drag(from start: PictureFraming, by translation: CGSize, snappingWithin distance: Double) -> Snap {
        guard translation != .zero else { return Snap() }
        viewport = start.viewport
        viewport.pan(by: translation)
        // The middle goes first, as something as large as the picture has all three in the same place.
        let x = closest(
            [Horizontal.center, .left, .right].map { ($0, line(for: $0), centerX(for: $0)) }
                + Self.thirds.map { (nil, $0 * size.width, centerX(for: .center, on: $0 * size.width)) },
            to: viewport.center.x, within: distance
        )
        let y = closest(
            [Vertical.center, .top, .bottom].map { ($0, line(for: $0), centerY(for: $0)) }
                + Self.thirds.map { (nil, $0 * size.height, centerY(for: .center, on: $0 * size.height)) },
            to: viewport.center.y, within: distance
        )
        (horizontal, vertical) = (x?.alignment, y?.alignment)
        viewport.center(on: CGPoint(x: x?.center ?? viewport.center.x, y: y?.center ?? viewport.center.y))
        return Snap(x: x?.line, y: y?.line)
    }

    /// A line of the picture to snap to, and the center of the viewport then. Thirds have no alignment.
    private typealias SnapPlace<Alignment> = (alignment: Alignment?, line: Double, center: Double)

    /// The first of those that are equally close.
    private func closest<Alignment>(
        _ places: [SnapPlace<Alignment>], to center: Double, within distance: Double
    ) -> SnapPlace<Alignment>? {
        func gap(_ place: SnapPlace<Alignment>) -> Double { abs(place.center - center) * viewport.scale }
        return places.filter { gap($0) < distance }.min { gap($0) < gap($1) }
    }

    // MARK: Calculating

    /// Around the subject, in points.
    private var padding: Double { isFilled ? 0 : subject.padding }

    /// Applies what is chosen. What isn't stays as it is.
    private mutating func update() {
        var scale = viewport.scale
        if let fit {
            let area = area
            let room = area.insetBy(
                dx: min(padding, area.width / 2 - 0.5), dy: min(padding, area.height / 2 - 0.5)
            )
            let scales = [room.width / subject.size.width, room.height / subject.size.height]
                .filter { $0.isFinite && $0 > 0 }
            if let fitting = fit == .whole ? scales.min() : scales.max() { scale = fitting }
        } else {
            // Everything that was in the picture stays in it.
            scale = handZoom.scale
                * min(size.width / handZoom.size.width, size.height / handZoom.size.height)
        }
        if scale.isFinite, scale > 0 { viewport.zoom(to: scale) }
        viewport.center(on: CGPoint(
            x: horizontal.map { centerX(for: $0) } ?? viewport.center.x,
            y: vertical.map { centerY(for: $0) } ?? viewport.center.y
        ))
    }

    /// Where the subject touches when it is aligned, from the left of the picture.
    private func line(for alignment: Horizontal) -> Double { area.minX + alignment.rawValue * area.width }
    private func line(for alignment: Vertical) -> Double { area.minY + alignment.rawValue * area.height }

    /// The middle of the picture on the plane, when the subject is aligned.
    /// - Parameter line: Where the subject touches, if not where it usually does.
    private func centerX(for alignment: Horizontal, on line: Double? = nil) -> Double {
        let outward = 2 * alignment.rawValue - 1, scale = viewport.scale
        return subject.center.x + outward * subject.size.width / 2 + outward * padding / scale
            - ((line ?? self.line(for: alignment)) - size.width / 2) / scale
    }

    private func centerY(for alignment: Vertical, on line: Double? = nil) -> Double {
        // The axis goes up.
        let outward = 1 - 2 * alignment.rawValue, scale = viewport.scale
        return subject.center.y + outward * subject.size.height / 2 + outward * padding / scale
            + ((line ?? self.line(for: alignment)) - size.height / 2) / scale
    }
}
