//
//  ExportPreview.swift
//  PlumaPlot
//

import SwiftUI

/// The picture as it is going to be, as large as there is room. Drag to move it, scroll or pinch to zoom, and twist
/// with two fingers to turn a fractal.
struct ExportPreview: View {
    let model: ExportModel
    /// They keep the last ones until there are new ones.
    @State private var contours = ContourUpdater()
    @State private var meshes = SpaceMeshUpdater()
    @FocusState private var isFocused: Bool
    @Environment(\.displayScale) private var displayScale

    /// How close something has to be to snap to it, on screen.
    private static let snapDistance = 8.0

    var body: some View {
        GeometryReader { geometry in
            let size = model.framing.size
            let scale = max(0.01, min(geometry.size.width / size.width, geometry.size.height / size.height))
            let frame = CGSize(width: size.width * scale, height: size.height * scale)
            picture
                // As many pixels as there are on screen, however large the picture gets.
                .environment(\.displayScale, displayScale * scale)
                .environment(\.colorScheme, model.options.colorScheme)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .frame(width: frame.width, height: frame.height)
                .clipped()
                .accessibilityHidden(true)
                .overlay { if model.isPicture { guides(scale: scale) } }
                .overlay { input(scale: scale) }
                .overlay { Rectangle().strokeBorder(.separator) }
                .background { Rectangle().fill(.background).shadow(color: .black.opacity(0.25), radius: 6, y: 2) }
                .focusable()
                .focused($isFocused)
                .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], phases: [.down, .repeat]) {
                    press($0)
                }
                .modifier(PreviewAccessibility(model: model))
                .opacity(model.isPicture ? 1 : 0.5)
                .disabled(!model.isPicture)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    // MARK: Picture

    @ViewBuilder private var picture: some View {
        let scene = model.framedScene
        switch scene.content {
        case .graph(let functions, let viewport):
            GraphView(
                functions: functions, viewport: .constant(viewport), isGridShown: scene.isGridShown,
                contours: contours, isInteractive: false
            )
        case .space(let functions, let viewport, let isSurfaceGridShown, let placement):
            SpaceGraphView(
                functions: functions, viewport: .constant(viewport), isGridShown: scene.isGridShown,
                isSurfaceGridShown: isSurfaceGridShown, meshes: meshes, placement: placement,
                isInteractive: false
            )
        case .fractal(let set, let viewport, let detail, let palette):
            FractalPicture(
                set: set, viewport: viewport, steps: FractalExplorer.steps(for: viewport, detail: detail),
                palette: palette, isExplorable: true
            )
            .overlay {
                if scene.isGridShown { PlaneGrid(viewport: viewport, variableName: set.variableName) }
            }
        }
    }

    // MARK: Guides

    private func guides(scale: Double) -> some View {
        Canvas { context, size in
            let layout = model.framing.layout
            if model.areCoveredPartsShown, layout.hasCoveredParts {
                let top = layout.coveredTop * scale, bottom = size.height - layout.coveredBottom * scale
                var parts = Path(CGRect(x: 0, y: 0, width: size.width, height: top))
                parts.addRect(CGRect(x: 0, y: bottom, width: size.width, height: size.height - bottom))
                context.fill(parts, with: .color(.gray.opacity(0.35)))
                drawLines(rows: [top, bottom], in: context, size: size, isDashed: true)
            }
            let places: [Double] = switch model.guides {
            case .none: []
            case .center: [0.5]
            case .thirds: PictureFraming.thirds
            }
            drawLines(
                columns: places.map { $0 * size.width }, rows: places.map { $0 * size.height },
                in: context, size: size, isDashed: true
            )
            let snap = model.snap
            drawLines(
                columns: [snap.x].compactMap(\.self).map { $0 * scale },
                rows: [snap.y].compactMap(\.self).map { $0 * scale },
                in: context, size: size, isDashed: false
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// White next to black, to be seen on any picture. The ones that something snapped to aren't dashed.
    ///
    /// - Parameters:
    ///   - columns: From the left, where lines go from top to bottom.
    ///   - rows: From the top, where lines go from side to side.
    private func drawLines(
        columns: [Double] = [], rows: [Double] = [], in context: GraphicsContext, size: CGSize, isDashed: Bool
    ) {
        var path = Path()
        for (axis, positions) in [(MathExpression.Axis.horizontal, columns), (.vertical, rows)] {
            let range = 1...max(1, size.length(along: axis) - 1)
            for position in positions {
                path.addLines(axis.line(at: position.clamped(to: range), across: size))
            }
        }
        let style = StrokeStyle(lineWidth: isDashed ? 1 : 1.5, dash: isDashed ? [5, 4] : [])
        context.stroke(path, with: .color(.black.opacity(isDashed ? 0.45 : 0.6)), lineWidth: isDashed ? 2 : 3)
        context.stroke(path, with: .color(isDashed ? .white : .accentColor), style: style)
    }

    // MARK: Input

    private func input(scale: Double) -> some View {
        let isSpace = model.scene.mode == .space
        func move(_ translation: CGSize) {
            // Like in Keynote.
            let snaps = !NSEvent.modifierFlags.contains(.command)
            model.drag(by: translation / scale, snappingWithin: snaps ? Self.snapDistance / scale : 0)
        }
        func pointOnPicture(_ location: CGPoint) -> CGPoint {
            CGPoint(x: location.x / scale, y: location.y / scale)
        }
        let turn = { model.turnCube(by: $0) }
        return GraphInput(
            onPan: isSpace && !model.movesCube ? turn : move,
            onZoom: { model.zoom(by: $0, around: pointOnPicture($1)) },
            // With Shift, it does the other one.
            onMove: isSpace ? (model.movesCube ? turn : move) : nil,
            // Only fractals turn.
            onRotate: { model.twist(by: $0, around: pointOnPicture($1)) },
            onRotateEnd: { model.endTwist(around: pointOnPicture($0)) },
            onPanEnd: {
                model.endDrag()
                // For the arrow keys.
                isFocused = true
            }
        )
    }

    private func press(_ press: KeyPress) -> KeyPress.Result {
        let isLarge = press.modifiers.contains(.shift)
        guard let direction = ArrowDirection.allCases.first(where: { $0.key == press.key })
        else { return .ignored }
        // Like dragging, where Shift moves the cube.
        if model.scene.mode == .space, !model.movesCube, !isLarge {
            model.turnCube(direction)
        } else {
            model.nudge(by: direction.offset(isLarge ? 10 : 1))
        }
        return .handled
    }
}

/// What can be dragged, for VoiceOver.
private struct PreviewAccessibility: ViewModifier {
    let model: ExportModel

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel("Preview")
            .accessibilityValue(value)
            .accessibilityActions {
                ForEach(ArrowDirection.allCases, id: \.self) { direction in
                    Button(moveTitle(direction)) { model.nudge(by: direction.offset(10)) }
                }
                if model.scene.mode == .space {
                    ForEach(ArrowDirection.allCases, id: \.self) { direction in
                        Button(direction.turnCommand.title) { model.turnCube(direction) }
                    }
                }
                if model.angle != nil {
                    ForEach(FractalTurn.allCases, id: \.self) { turn in
                        Button(turn.title) { model.rotate(turn) }
                    }
                }
            }
    }

    private func moveTitle(_ direction: ArrowDirection) -> String {
        switch direction {
        case .left: "Move Left"
        case .right: "Move Right"
        case .up: "Move Up"
        case .down: "Move Down"
        }
    }

    private var value: String {
        let angle = FractalTurn.description(of: model.angle ?? 0)
        return "\(model.options.shape.title), showing \(model.subjectKind.title)"
            + (angle.isEmpty ? "" : ", \(angle)")
    }
}
