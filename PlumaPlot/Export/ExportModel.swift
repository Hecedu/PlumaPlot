//
//  ExportModel.swift
//  PlumaPlot
//

import SwiftUI

/// What is chosen in the sheet for an export, and the picture that comes of it.
@Observable final class ExportModel {
    enum Guides: CaseIterable {
        case none, center, thirds

        var title: String {
            switch self {
            case .none: "None"
            case .center: "Center"
            case .thirds: "Thirds"
            }
        }
    }

    let choices: ExportChoices
    /// As in the window, but for the changes that the sheet has controls for.
    private(set) var scene: ExportScene
    private(set) var framing: PictureFraming
    var options: ExportOptions {
        didSet {
            let layout = options.layout(in: scene.size)
            if layout != framing.layout { framing.change(to: layout) }
        }
    }

    /// On top of the preview, and never in the file.
    var guides = Guides.none
    var areCoveredPartsShown = true
    /// Whether dragging moves the cube of the 3D graph rather than turning it.
    var movesCube = false
    /// Where the subject snapped to, while dragging.
    private(set) var snap = PictureFraming.Snap()
    @ObservationIgnored private var drag: (start: PictureFraming, translation: CGSize)?
    @ObservationIgnored private var twistSnapping = TwistSnapping()

    init(scene: ExportScene, options: ExportOptions = ExportOptions()) {
        var options = options
        choices = scene.choices
        if !choices.formats.contains(options.format) { options.format = .png }
        self.scene = scene
        self.options = options
        framing = scene.framing(for: options.layout(in: scene.size))
    }

    /// What gets exported.
    var framedScene: ExportScene { scene.framed(by: framing) }

    /// A 3D model has no sides, and always all of the cube.
    var isPicture: Bool { options.format != .stl }

    // MARK: Shape

    var isPortrait: Bool {
        get { framing.size.height > framing.size.width }
        set {
            guard newValue != isPortrait, options.shape.canSwapSides else { return }
            if options.shape == .custom {
                let pixels = options.customPixels
                options.customPixels = CGSize(width: pixels.height, height: pixels.width)
            } else {
                options.areSidesSwapped.toggle()
            }
        }
    }

    var isGridShown: Bool {
        get { scene.isGridShown }
        set { scene.isGridShown = newValue }
    }

    // MARK: Placement

    var subjectKind: PictureSubject.Kind {
        get { framing.subjectKind }
        set { framing.select(newValue) }
    }

    var horizontal: PictureFraming.Horizontal? {
        get { framing.horizontal }
        set { if let newValue { framing.align(newValue) } }
    }

    var vertical: PictureFraming.Vertical? {
        get { framing.vertical }
        set { if let newValue { framing.align(newValue) } }
    }

    var fit: PictureFraming.Fit? {
        get { framing.fit }
        set { if let newValue { framing.zoom(to: newValue) } }
    }

    var margin: Double {
        get { framing.margin }
        set { framing.setMargin(newValue) }
    }

    func reset() {
        if scene.turnedAngle != nil {
            scene.turnedAngle = nil
            framing.change(to: scene.subjects)
        }
        framing.reset()
    }

    func zoom(by factor: Double) { framing.zoom(by: factor) }
    func zoom(by factor: Double, around anchor: CGPoint) { framing.zoom(by: factor, around: anchor) }

    /// - Parameter translation: Since the last call, in points of the picture.
    /// - Parameter distance: How close something has to be to snap to it.
    func drag(by translation: CGSize, snappingWithin distance: Double) {
        var drag = drag ?? (framing, .zero)
        drag.translation.width += translation.width
        drag.translation.height += translation.height
        self.drag = drag
        let snap = framing.drag(from: drag.start, by: drag.translation, snappingWithin: distance)
        let isNew = (snap.x != nil && snap.x != self.snap.x) || (snap.y != nil && snap.y != self.snap.y)
        if isNew { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default) }
        if snap != self.snap { self.snap = snap }
    }

    func endDrag() {
        drag = nil
        snap = PictureFraming.Snap()
    }

    func nudge(by distance: CGSize) { framing.nudge(by: distance) }

    // MARK: Turning a fractal

    /// In radians and counterclockwise. Missing in the other modes.
    var angle: Double? { scene.pictureAngle }

    /// Follows two fingers, with the same quarter turns to feel as in the window. Returns whether one has just caught
    /// it.
    /// - Parameter anchor: The pointer on the picture.
    @discardableResult func twist(by turn: Double, around anchor: CGPoint) -> Bool {
        guard let start = angle else { return false }
        let (angle, isCaught) = twistSnapping.twist(from: start, by: turn)
        if let angle { self.turn(to: angle, around: anchor, isByHand: true) }
        if isCaught { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default) }
        return isCaught
    }

    func endTwist(around anchor: CGPoint) {
        guard let angle, let quarter = twistSnapping.end(at: angle) else { return }
        turn(to: quarter, around: anchor, isByHand: true)
    }

    /// Goes to the next quarter turn. What isn't aligned turns around the middle of the picture.
    func rotate(_ side: FractalTurn) {
        guard let angle else { return }
        turn(
            to: TwistSnapping.quarter(after: angle, on: side),
            around: CGRect(origin: .zero, size: framing.size).center, isByHand: false
        )
    }

    private func turn(to angle: Double, around anchor: CGPoint, isByHand: Bool) {
        guard let start = self.angle else { return }
        var viewport = framing.viewport.turnedBack(to: start)
        viewport.turn(to: angle, around: anchor, in: framing.size)
        scene.turnedAngle = viewport.angle
        framing.turn(to: scene.subjects, center: viewport.upright.center, isByHand: isByHand)
        // Dragging goes on from here.
        if drag != nil { drag = (framing, .zero) }
    }

    // MARK: Turning the cube

    func turnCube(by translation: CGSize) { changeCube { $0.turn(by: translation) } }
    func turnCube(_ direction: ArrowDirection) { changeCube { $0.direction.turn(direction) } }

    /// The cube stays aligned.
    private func changeCube(_ change: (inout SpaceViewport) -> Void) {
        guard var viewport = scene.spaceViewport else { return }
        change(&viewport)
        scene.spaceViewport = viewport
        framing.change(to: scene.subjects)
    }
}
