//
//  FractalExplorer.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// Which sets are shown, and how. One is large, to explore, and the other small.
nonisolated struct FractalExplorer {
    private(set) var formula = FractalFormula.mandelbrot
    /// How each formula was left.
    private var explorations: [FractalFormula.ID: Exploration] = [:]

    private struct Exploration {
        var c: Complex
        var mandelbrot = SetView()
        var julia = SetView()
    }

    private struct SetView {
        /// Missing until moved or zoomed. Until then, all of the set is shown at any size.
        var viewport: GraphViewport?
        /// The one that was picked last, until it is left.
        var part: FractalPlace.Part?
    }

    /// Of the formula that is shown.
    private var exploration: Exploration {
        get { explorations[formula.id] ?? Exploration(c: formula.firstPoint) }
        set { explorations[formula.id] = newValue }
    }

    /// Of the large set.
    private var largeView: SetView {
        get { isJuliaLarge ? exploration.julia : exploration.mandelbrot }
        set {
            if isJuliaLarge { exploration.julia = newValue } else { exploration.mandelbrot = newValue }
        }
    }

    /// The point of the Mandelbrot set, or of that of another formula, that the Julia set is for.
    var c: Complex {
        get { exploration.c }
        set { exploration.c = newValue }
    }

    /// From where the point was grabbed to its middle, so that it doesn't jump.
    private var grabOffset = CGSize.zero
    private(set) var isJuliaLarge = false
    /// Where the small set is, or the button that shows it again.
    var thumbnailCorner = FractalCorner.bottomLeft
    var isThumbnailHidden = false
    var palette = FractalPalette.all[0]
    /// One's own that is being changed, in place of the others to pick.
    var editedPaletteID: FractalPalette.ID?
    /// Multiplies the number of steps.
    var detail = 1.0
    static let detailRange = 1.0...10
    /// On the large picture.
    var isGridShown = false

    /// What the sidebar shows, as all of it at once would be too tall for most windows.
    enum SidebarPage: CaseIterable { case formula, juliaSet, style }
    var sidebarPage = SidebarPage.formula

    /// What a picker in the sidebar offers.
    enum PickerTab { case sets, places }
    var formulaTab = PickerTab.sets
    var juliaTab = PickerTab.sets
    /// A place that was saved from the menu bar, to be named in its gallery.
    var placeToNameID: SavedPlace.ID?

    /// Missing unless a zoom or a turn is on its way.
    private var glide: Glide?
    /// How often the large picture went somewhere else at once, rather than by moving or zooming.
    private(set) var jumpCount = 0

    var largeSet: FractalSet { isJuliaLarge ? juliaSet : mandelbrotSet }
    var smallSet: FractalSet { isJuliaLarge ? mandelbrotSet : juliaSet }
    private var mandelbrotSet: FractalSet { FractalSet(rule: formula.rule) }
    /// Large or small.
    var juliaSet: FractalSet { .julia(formula.rule, c: c) }

    // MARK: Formula

    /// Those that came with a file, which may not be among one's own. They stay in this window.
    private(set) var fileFormulas: [FractalFormula] = []
    /// Takes the place of one of one's own that is gone.
    private var lastFamous = FractalFormula.mandelbrot
    /// Whether the fields of the saved formula that is shown are there, in place of the picker.
    var isFormulaEdited = false

    /// Shows the formula's set of all c where it was left.
    mutating func open(_ newFormula: FractalFormula) {
        guard newFormula.id != formula.id else {
            if isJuliaLarge { swap() }
            return
        }
        endGlide()
        formula = newFormula
        remember(newFormula)
        isFormulaEdited = false
        isJuliaLarge = false
        jumpCount += 1
    }

    private mutating func remember(_ formula: FractalFormula) {
        if FractalFormula.famous.contains(where: { $0.id == formula.id }) { lastFamous = formula }
    }

    /// Goes on with a copy of the formula, without a change to the picture.
    mutating func adopt(_ copy: FractalFormula, in size: CGSize) {
        var exploration = exploration
        // The whole set would be another part of the plane.
        exploration.mandelbrot.viewport = exploration.mandelbrot.viewport ?? mandelbrotSet.home(in: size)
        explorations[copy.id] = exploration
        formula = copy
    }

    /// Keeps up with a change to those that were saved. If the one in use is gone, the last famous one
    /// takes its place.
    mutating func updateFormulas(from saved: [FractalFormula]) {
        guard case .saved = formula.id else { return }
        let new = (saved + fileFormulas).first { $0.id == formula.id } ?? lastFamous
        if new.id == formula.id { formula = new } else { open(new) }
    }

    /// For one that is deleted, not just taken out of one's own by undoing.
    mutating func dropFileFormula(_ id: FractalFormula.ID) { fileFormulas.removeAll { $0.id == id } }

    // MARK: Files

    /// What a file keeps.
    struct Content: Equatable, Sendable {
        /// Where a set was left. Missing if it wasn't moved.
        struct View: Equatable, Sendable {
            var center: Complex
            var scale: Double
            var angle = 0.0
        }

        /// How a formula was left.
        struct Visit: Equatable, Sendable {
            var formulaID: FractalFormula.ID
            var c: Complex
            var mandelbrotView: View?
            var juliaView: View?
        }

        var formulaID = FractalFormula.ID.mandelbrot
        /// Copies of the one in use, if it is one's own, and of those that came with the file.
        var savedFormulas: [SavedFormula] = []
        var visits: [Visit] = []
        var isJuliaLarge = false
        var thumbnailCorner = FractalCorner.bottomLeft
        var isThumbnailHidden = false
        var palette = FractalPalette.all[0]
        var detail = 1.0
        var isGridShown = false
    }

    var content: Content {
        func view(_ viewport: GraphViewport?) -> Content.View? {
            viewport.map { Content.View(center: Complex($0.center), scale: $0.scale, angle: $0.angle) }
        }
        return Content(
            formulaID: formula.id,
            savedFormulas: ([formula] + fileFormulas.filter { $0.id != formula.id }).compactMap(\.saved),
            visits: explorations.map { id, exploration in
                Content.Visit(
                    formulaID: id, c: exploration.c, mandelbrotView: view(exploration.mandelbrot.viewport),
                    juliaView: view(exploration.julia.viewport)
                )
            }.sorted { $0.formulaID.savedName < $1.formulaID.savedName },
            isJuliaLarge: isJuliaLarge, thumbnailCorner: thumbnailCorner,
            isThumbnailHidden: isThumbnailHidden, palette: palette, detail: detail, isGridShown: isGridShown
        )
    }

    init() {}

    /// - Parameters:
    ///   - formulas: One's own. Those of the file are used even if they aren't there, or differ by now.
    ///   - palettes: All there are. That of the file is used even if it isn't one of them.
    init(_ content: Content, formulas: [FractalFormula], palettes: [FractalPalette]) {
        isJuliaLarge = content.isJuliaLarge
        thumbnailCorner = content.thumbnailCorner
        isThumbnailHidden = content.isThumbnailHidden
        detail = content.detail.clamped(to: Self.detailRange)
        isGridShown = content.isGridShown
        let palette = content.palette, known = palettes.first { $0.id == palette.id }
        self.palette = known == nil || known?.stops == palette.stops
            ? known ?? palette
            : FractalPalette(id: UUID().uuidString, name: palette.name, stops: palette.stops)

        var newIDs: [FractalFormula.ID: FractalFormula.ID] = [:]
        for saved in content.savedFormulas where !saved.name.isBlankName {
            let known = formulas.first { $0.id == .saved(saved.id) }
            if let known, known.text == saved.text, known.startText == saved.start { continue }
            let copy = SavedFormula(
                id: known == nil ? saved.id : UUID().uuidString, name: saved.name, text: saved.text,
                start: saved.start, point: saved.point
            )
            guard let formula = try? FractalFormula.saved(copy) else { continue }
            fileFormulas.append(formula)
            newIDs[.saved(saved.id)] = formula.id
        }
        let id = newIDs[content.formulaID] ?? content.formulaID
        if let current = (FractalFormula.famous + formulas + fileFormulas).first(where: { $0.id == id }) {
            formula = current
            remember(current)
        }

        func restored(_ view: Content.View?) -> SetView {
            SetView(viewport: view.map {
                GraphViewport(
                    center: $0.center.point, scale: $0.scale, angle: $0.angle,
                    scaleRange: FractalSet.scaleRange
                )
            })
        }
        for visit in content.visits {
            explorations[newIDs[visit.formulaID] ?? visit.formulaID] = Exploration(
                c: visit.c, mandelbrot: restored(visit.mandelbrotView), julia: restored(visit.juliaView)
            )
        }
    }

    // MARK: Position

    // Sizes and viewports are for the part of the large picture that is in view. When the sidebar slides or
    // the window is resized, a set that was moved keeps its middle, and any other fits what is in view.

    /// Shows all of the large set.
    func home(in size: CGSize) -> GraphViewport { largeSet.home(in: size) }

    /// The visible part of the large set.
    func viewport(in size: CGSize) -> GraphViewport { largeView.viewport ?? home(in: size) }

    /// Takes over from a glide, except that a command to rotate is still carried out.
    mutating func setViewport(_ viewport: GraphViewport, in size: CGSize) {
        glide?.goalScale = viewport.scale
        if glide?.goalAngle == nil { glide = nil }
        largeView = SetView(viewport: viewport == home(in: size) ? nil : viewport)
    }

    /// Goes back to all of the large set, upright.
    mutating func goHome(in size: CGSize) {
        glide = nil
        setViewport(home(in: size), in: size)
        jumpCount += 1
    }

    // MARK: Colors

    /// Keeps up with a change to the palettes there are. If the one in use is gone, the one before it
    /// takes its place.
    mutating func updatePalette(from old: [FractalPalette], to new: [FractalPalette]) {
        guard let index = old.firstIndex(where: { $0.id == palette.id }) else { return }
        for id in old[...index].reversed().map(\.id) {
            guard let next = new.first(where: { $0.id == id }) else { continue }
            if palette != next { palette = next }
            return
        }
    }

    // MARK: Gliding

    private struct Glide {
        var goalScale: Double
        /// Missing if it doesn't turn.
        var goalAngle: Double?
        /// This can be the longer way around.
        var remainingTurn = 0.0
        /// What is there on screen stays there.
        var anchor: CGPoint
    }

    /// In seconds. How long it takes to come almost three times as close to the goal.
    private static let glideTime = 0.04
    /// Too close to the goal to see a difference.
    private static let glideTolerance = 0.002
    private static let turnTolerance = 0.0005

    var isGliding: Bool { glide != nil }

    /// Zooms by a step that would be a visible jump. It can glide there, which takes `advanceGlide`.
    /// Further steps in the meantime add to it.
    mutating func zoom(by factor: Double, around anchor: CGPoint, in size: CGSize, glides: Bool) {
        var viewport = viewport(in: size)
        let start = viewport.scale
        viewport.zoom(by: (glide?.goalScale ?? start) / start * factor, around: anchor, in: size)
        guard glides else {
            setViewport(viewport, in: size)
            return
        }
        var next = glide ?? Glide(goalScale: start, anchor: anchor)
        (next.goalScale, next.anchor) = (viewport.scale, anchor)
        glide = viewport.scale == start && next.goalAngle == nil ? nil : next
    }

    /// Fast at first, and slower towards the end.
    mutating func advanceGlide(by seconds: Double, in size: CGSize) {
        guard var glide else { return }
        var viewport = viewport(in: size)
        let remainingZoom = glide.goalScale / viewport.scale, part = 1 - exp(-seconds / Self.glideTime)
        let isDone = abs(log(remainingZoom)) < Self.glideTolerance
            && abs(glide.remainingTurn) < Self.turnTolerance
        viewport.zoom(by: isDone ? remainingZoom : pow(remainingZoom, part), around: glide.anchor, in: size)
        if let angle = glide.goalAngle {
            let step = glide.remainingTurn * part
            viewport.turn(to: isDone ? angle : viewport.angle + step, around: glide.anchor, in: size)
            glide.remainingTurn -= step
        }
        self.glide = nil
        setViewport(viewport, in: size)
        if !isDone { self.glide = glide }
    }

    /// Finishes a turn at once, before something else is shown.
    private mutating func endGlide() {
        if let angle = glide?.goalAngle { largeView.viewport?.turn(to: angle) }
        glide = nil
    }

    // MARK: Turning

    private var snapping = TwistSnapping()

    /// Follows two fingers that turn the picture counterclockwise. Returns whether a quarter turn has just
    /// caught it, which can be felt.
    mutating func twist(by turn: Double, around anchor: CGPoint, in size: CGSize) -> Bool {
        glide = nil
        var viewport = viewport(in: size)
        let (angle, isCaught) = snapping.twist(from: viewport.angle, by: turn)
        guard let angle else { return false }
        viewport.turn(to: angle, around: anchor, in: size)
        setViewport(viewport, in: size)
        return isCaught
    }

    /// Settles at a quarter turn that is close.
    mutating func endTwist(around anchor: CGPoint, in size: CGSize, glides: Bool) {
        let angle = viewport(in: size).angle
        guard let quarter = snapping.end(at: angle) else { return }
        turn(by: quarter - angle, around: anchor, in: size, glides: glides)
    }

    /// Goes to the next quarter turn, around the middle of the part in view like the zoom buttons. Further
    /// ones in the meantime add to it.
    mutating func rotate(_ direction: FractalTurn, in area: GraphArea, glides: Bool) {
        let size = area.visibleSize, start = glide?.goalAngle ?? viewport(in: size).angle
        turn(
            by: TwistSnapping.quarter(after: start, on: direction) - start, around: area.visibleFrame.center,
            in: size, glides: glides
        )
        if !glides { jumpCount += 1 }
    }

    /// Further than a glide that is on its way.
    private mutating func turn(by turn: Double, around anchor: CGPoint, in size: CGSize, glides: Bool) {
        var viewport = viewport(in: size)
        var next = glide ?? Glide(goalScale: viewport.scale, anchor: anchor)
        next.goalAngle = (next.goalAngle ?? viewport.angle) + turn
        next.remainingTurn += turn
        next.anchor = anchor
        glide = glides ? next : nil
        guard !glides, let angle = next.goalAngle else { return }
        viewport.turn(to: angle, around: anchor, in: size)
        setViewport(viewport, in: size)
    }

    // MARK: Detail

    /// How many steps to try before a point counts as inside. Details further in take more of them.
    func steps(for viewport: GraphViewport) -> Int { Self.steps(for: viewport, detail: detail) }

    static func steps(for viewport: GraphViewport, detail: Double = 1) -> Int {
        Int((usualSteps(atZoom: viewport.scale / 200).rounded() * detail).rounded())
    }

    /// Without extra detail. The whole set takes 200 in a full window, where the zoom is about 1.
    static func usualSteps(atZoom zoom: Double) -> Double { 200 + 80 * log2(max(1, zoom)) }

    // MARK: Moving the point

    /// How far from its middle the point can be grabbed. A little more than its ring.
    private static let grabDistance = 10.0

    /// What the large or the small picture shows, if that is the Mandelbrot set.
    private func mandelbrotViewport(in size: CGSize, isSmall: Bool) -> GraphViewport? {
        guard isSmall == isJuliaLarge else { return nil }
        return isSmall ? mandelbrotSet.home(in: size) : viewport(in: size)
    }

    /// Where the point is on that picture.
    private func mark(in size: CGSize, isSmall: Bool) -> CGPoint? {
        mandelbrotViewport(in: size, isSmall: isSmall)?.screenPoint(x: c.re, y: c.im, in: size)
    }

    func isOnPoint(_ location: CGPoint, in size: CGSize, isSmall: Bool = false) -> Bool {
        guard let mark = mark(in: size, isSmall: isSmall) else { return false }
        return mark.distance(to: location) <= Self.grabDistance
    }

    /// Returns whether the point is there to be moved.
    mutating func grabPoint(at location: CGPoint, in size: CGSize, isSmall: Bool = false) -> Bool {
        guard isOnPoint(location, in: size, isSmall: isSmall),
              let mark = mark(in: size, isSmall: isSmall) else { return false }
        grabOffset = CGSize(width: mark.x - location.x, height: mark.y - location.y)
        return true
    }

    /// Moves the point to the pointer, where it is grabbed. Returns whether it can be there, as a Julia set
    /// has no place for it.
    mutating func placePoint(at location: CGPoint, in size: CGSize, isSmall: Bool = false) -> Bool {
        guard mandelbrotViewport(in: size, isSmall: isSmall) != nil else { return false }
        grabOffset = .zero
        movePoint(to: location, in: size, isSmall: isSmall)
        return true
    }

    /// Moves the grabbed point along with the pointer.
    mutating func movePoint(to location: CGPoint, in size: CGSize, isSmall: Bool = false) {
        guard let viewport = mandelbrotViewport(in: size, isSmall: isSmall) else { return }
        let mark = CGPoint(x: location.x + grabOffset.width, y: location.y + grabOffset.height)
        let point = Complex(viewport.mathPoint(at: mark, in: size))
        // The decimals that make a difference on screen.
        let exponent = -max(4, log10(viewport.scale).rounded(.up))
        c = Complex(
            re: point.re.rounded(toPowerOfTen: exponent), im: point.im.rounded(toPowerOfTen: exponent)
        )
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

    /// What the small picture has.
    var smallSetName: String { isJuliaLarge ? formula.setName : "Julia Set" }

    /// Makes the small set the large one.
    mutating func swap() {
        endGlide()
        isJuliaLarge.toggle()
    }

    // MARK: Places

    /// The part of the large set that is in view, which then counts as one that was picked.
    mutating func capturePart(in size: CGSize) -> FractalPlace.Part {
        if let part = largeView.part { return part }
        let viewport = viewport(in: size)
        let part = FractalPlace.Part(
            center: Complex(viewport.center), width: size.width / viewport.scale, angle: viewport.angle
        )
        largeView.part = part
        return part
    }

    mutating func visit(_ place: FractalPlace, in size: CGSize) {
        endGlide()
        if let c = place.set.c { self.c = c }
        isJuliaLarge = place.set.c != nil
        setViewport(place.viewport(in: size), in: size)
        largeView.part = place.part
        jumpCount += 1
    }

    /// Whether the large picture is still as it was when picking the place.
    func isShowing(_ place: FractalPlace, in size: CGSize) -> Bool {
        guard largeSet == place.set else { return false }
        guard let part = place.part else { return viewport(in: size) == home(in: size) }
        return part == largeView.part
    }

    /// Whether it is the Julia set that is shown, large or small, or any part of it.
    func isUsingJuliaSet(of place: FractalPlace) -> Bool { juliaSet == place.set }
}

/// Somewhere worth a look.
nonisolated struct FractalPlace: Identifiable, Sendable {
    /// A part of the plane, as wide as the view.
    struct Part: Equatable, Sendable {
        let center: Complex
        let width: Double
        var angle = 0.0
    }

    let name: String
    let set: FractalSet
    /// Missing to show the whole set.
    var part: Part?
    /// Says more than the name, if that is short.
    var explanation: String?
    /// Only for one's own, whose names can be the same.
    var savedID: SavedPlace.ID?

    var id: String { savedID ?? name }

    func viewport(in size: CGSize) -> GraphViewport {
        var viewport = set.home(in: size)
        if let part {
            viewport.show(center: part.center.point, width: part.width, in: size)
            viewport.turn(to: part.angle)
        }
        return viewport
    }

    static func whole(_ set: FractalSet) -> FractalPlace { FractalPlace(name: "Whole Set", set: set) }

    /// The set of all c, and parts of it by their center and width.
    static func places(
        in rule: FractalRule, _ parts: [(name: String, re: Double, im: Double, width: Double)]
    ) -> [FractalPlace] {
        let set = FractalSet(rule: rule)
        return [whole(set)] + parts.map { name, re, im, width in
            FractalPlace(name: name, set: set, part: Part(center: Complex(re: re, im: im), width: width))
        }
    }

    static func juliaSets(
        of rule: FractalRule, _ points: [(name: String, re: Double, im: Double)]
    ) -> [FractalPlace] {
        points.map { name, re, im in
            FractalPlace(name: name, set: .julia(rule, c: Complex(re: re, im: im)))
        }
    }

    static let mandelbrot = places(in: .classic, [
        ("Seahorse Valley", -0.745, 0.11, 0.03), ("Elephant Valley", 0.28, 0.0085, 0.03),
        ("Triple Spiral", -0.088, 0.654, 0.02), ("Mini Mandelbrot", -1.76, 0, 0.12),
        ("Deep Spiral", -0.743643887037151, 0.131825904205330, 1e-9),
        ("Scepter Valley", -1.36, 0.005, 0.1), ("Lightning", -0.1592, -1.0338, 0.06),
        ("Starfish", -0.374004139, 0.659792175, 0.012), ("Seahorse Tail", -0.7435669, 0.1314023, 0.0023),
        ("Sun", -0.776592847, -0.136640848, 0.0003), ("Julia Island", -1.768778833, -0.001738996, 2e-7),
    ])

    static let julia = juliaSets(of: .classic, [
        // The one shown at first. It is one of the first two described, by Fatou in 1906: his
        // (z + z²) / 2 is the same as z² + 3/16, moved and scaled. The other, z² + 2, is all dust, and
        // outside of the Mandelbrot set.
        ("Fatou 1906", 3.0 / 16, 0),
        ("Rabbit", -0.123, 0.745), ("Dendrite", 0, 1), ("San Marco", -0.75, 0),
        ("Siegel Disk", -0.390541, -0.586788), ("Galaxies", -0.8, 0.156), ("Airplane", -1.7549, 0),
        ("Cauliflower", 0.25, 0), ("Dragon", 0.36, 0.1), ("Starfish", -0.5044, 0.5628),
        ("Pinwheels", -0.4656, 0.5616), ("Swirls", 0.285, 0.01),
    ])
}
