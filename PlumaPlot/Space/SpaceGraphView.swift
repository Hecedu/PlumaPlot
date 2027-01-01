//
//  SpaceGraphView.swift
//  PlumaPlot
//

import SwiftUI
import simd

/// A part of space to outline, such as the range that is searched. An axis without a range goes through
/// all of the cube.
typealias SpaceRange = [SpaceAxis: ClosedRange<Double>]

/// The functions in a cube of space. Drag to turn it, or drag a curve or point to trace it; scroll or
/// pinch to zoom, and drag with Shift to move.
struct SpaceGraphView: View {
    let functions: [PlottedFunction]
    var markers: [GraphMarker] = []
    var markerColor = Color.primary
    /// Outlined in the color of the markers.
    var range: SpaceRange?
    /// Drawn thicker than other lines, such as where two surfaces meet.
    var highlights: [[SpacePoint]] = []
    @Binding var viewport: SpaceViewport
    /// How much the sidebar covers on the right. The cube is in the middle of the rest, and labels stay clear
    /// of the sidebar.
    var coveredWidth = 0.0
    /// With the axes, and the numbers and names on them.
    var isGridShown = true
    /// Lines at round numbers on the surfaces.
    var isSurfaceGridShown = false
    /// Whether dragging a surface traces it. Holding Option does as well.
    var tracesSurfaces = false
    var meshes = SpaceMeshUpdater()
    /// For a file, in place of one that can be turned.
    var stillPicture: CGImage?
    /// Where the cube is in a picture for a file, if not in the middle.
    var placement: GraphViewport?
    /// Not in a picture for a file.
    var isInteractive = true

    @State private var trace: SpaceTrace?
    @State private var pipelines = SpacePipelines.ready
    @State private var isUnsupported = false
    @Environment(\.self) private var environment
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let visibleSize = visibleSize(of: size)
            let projection = SpaceProjection(viewport: viewport, size: visibleSize, placement: placement)
            let tracer = SpaceTracer(projection: projection, meshes: meshes.results)
            let requests = requests
            ZStack {
                if let stillPicture {
                    Image(decorative: stillPicture, scale: 1).resizable()
                } else if let pipelines {
                    SpacePictureView(
                        picture: picture(
                            size: size, scale: displayScale, meshes: meshes.results,
                            environment: currentEnvironment, hasIncreasedContrast: contrast == .increased
                        ),
                        pipelines: pipelines
                    )
                }
                Canvas { context, _ in
                    if isGridShown { drawLabels(projection, in: context, visibleSize: visibleSize) }
                    drawRange(projection, in: context)
                    context.drawMarkers(
                        markers.map { marker in
                            let point = SpacePoint(marker.point.x, marker.point.y, marker.point.z ?? 0)
                            return (projection.screenPoint(point), marker.isHighlighted, marker.label)
                        },
                        color: markerColor, visibleSize: visibleSize
                    )
                    drawTrace(tracer, in: context, visibleSize: visibleSize)
                }
                if isUnsupported {
                    ContentUnavailableView(
                        "3D Graphs Aren’t Available", systemImage: "cube",
                        description: Text("This Mac’s graphics chip can’t draw them.")
                    )
                }
            }
            .accessibilityElement()
            .accessibilityLabel("3D graph")
            .accessibilityValue(accessibilityValue)
            .accessibilityActions {
                ForEach(ArrowDirection.allCases, id: \.self) { direction in
                    Button(direction.turnCommand.title) { viewport.direction.turn(direction) }
                }
            }
            .onChange(of: requests, initial: true) { meshes.update(to: requests) }
            .overlay { if isInteractive {
                GraphInput(
                    onPan: { viewport.turn(by: $0) },
                    // The cube stays in the middle.
                    onZoom: { factor, _ in viewport.zoom(by: factor) },
                    onMove: { viewport.move(by: $0, in: visibleSize) },
                    onRotate: { angle, _ in
                        // Seen from below, it goes the other way around.
                        viewport.direction.turn(right: viewport.direction.pitch < 0 ? -angle : angle, up: 0)
                    },
                    isOnCurve: { grab(at: $0, with: tracer) != nil },
                    onTraceStart: { location in
                        trace = grab(at: location, with: tracer)
                        return trace != nil
                    },
                    onTrace: { location in
                        trace?.pointer = location
                        if let trace { self.trace?.last = tracer.point(for: trace, in: functions) }
                    },
                    onTraceEnd: { trace = nil }
                )
                // The pointer would change over the sidebar.
                .padding(.trailing, coveredWidth)
            } }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .task {
            guard pipelines == nil else { return }
            pipelines = await SpacePipelines.load()
            isUnsupported = pipelines == nil
        }
    }

    private func grab(at location: CGPoint, with tracer: SpaceTracer) -> SpaceTrace? {
        tracer.grab(
            at: location, in: functions,
            includesSurfaces: tracesSurfaces || NSEvent.modifierFlags.contains(.option)
        )
    }

    /// Those of hidden functions are for their notes.
    private var requests: [PlottedFunction.ID: SpaceMeshRequest] {
        var requests: [PlottedFunction.ID: SpaceMeshRequest] = [:]
        for function in functions {
            requests[function.id] = function.meshRequest(in: viewport.region, hasWalls: viewport.hasWalls)
        }
        return requests
    }

    private func visibleSize(of size: CGSize) -> CGSize {
        GraphArea(size: size, coveredWidth: coveredWidth).visibleSize
    }

    /// SwiftUI only keeps those values up to date that were used before, and there is no picture at first.
    private var currentEnvironment: EnvironmentValues {
        var environment = environment
        environment.colorScheme = colorScheme
        return environment
    }

    /// For the window or a file.
    /// - Parameter scale: Pixels per point.
    func picture(
        size: CGSize, scale: Double, meshes: [PlottedFunction.ID: SpaceMesh], environment: EnvironmentValues,
        hasIncreasedContrast: Bool = false
    ) -> SpacePicture {
        let visibleSize = visibleSize(of: size)
        let projection = SpaceProjection(viewport: viewport, size: visibleSize, placement: placement)
        func components(_ color: Color) -> SIMD4<Float> {
            let color = color.resolve(in: environment)
            return simd_clamp(SIMD4(color.red, color.green, color.blue, color.opacity), .zero, .one)
        }
        return SpacePicture(
            projection: projection, size: size, displayScale: scale,
            items: functions.filter(\.isVisible).map { function in
                SpacePicture.Item(
                    statement: function.spaceStatement, mesh: meshes[function.id],
                    points: function.spacePoints, color: components(function.color),
                    thickness: function.thickness, lineStyle: function.lineStyle
                )
            },
            highlights: highlights.map { $0.map(projection.region.unit) },
            isGridShown: isGridShown, isSurfaceGridShown: isSurfaceGridShown,
            background: components(Color(nsColor: .textBackgroundColor)), foreground: components(.primary),
            hasIncreasedContrast: hasIncreasedContrast
        )
    }

    private var accessibilityValue: String {
        SpaceAxis.allCases.map { axis in
            let range = viewport.region.range(along: axis)
            let ends = [range.lowerBound, range.upperBound].map {
                $0.formatted(.number.precision(.significantDigits(1...6)))
            }
            return "\(axis.name) from \(ends[0]) to \(ends[1])"
        }.joined(separator: ", ")
    }

    // MARK: On top

    private func drawLabels(
        _ projection: SpaceProjection, in context: GraphicsContext, visibleSize: CGSize
    ) {
        let grid = SpaceGrid(projection: projection)
        var frames: [CGRect] = []
        // Names go first where they meet numbers.
        for label in grid.labels.sorted(by: { $0.isName && !$1.isName }) {
            let (text, size) = context.measured(
                label.isName
                    ? .axisName(label.text)
                    : Text(label.text).font(.caption.monospacedDigit())
                        .foregroundStyle(contrast == .increased ? .primary : .secondary),
                in: visibleSize
            )
            // As far from the edge in every direction.
            let distance = (label.isName ? 30.0 : 7)
                + abs(label.direction.dx) * size.width / 2 + abs(label.direction.dy) * size.height / 2
            let frame = CGRect(center: label.point + distance * label.direction, size: size)
            guard !frames.contains(where: { $0.insetBy(dx: -3, dy: -1).intersects(frame) }) else { continue }
            frames.append(frame)
            context.draw(text, in: frame)
        }
    }

    private func drawRange(_ projection: SpaceProjection, in context: GraphicsContext) {
        guard let range else { return }
        let region = projection.region
        let sides = SpaceAxis.allCases.map { range[$0] ?? region.range(along: $0) }
        var path = Path()
        for axis in SpaceAxis.allCases {
            for (first, second) in [(false, false), (false, true), (true, false), (true, true)] {
                func corner(_ isUpper: Bool) -> SpacePoint {
                    region.unit(SpacePoint { other in
                        let isUpper = other == axis ? isUpper : other == axis.others.first ? first : second
                        return isUpper ? sides[other.rawValue].upperBound : sides[other.rawValue].lowerBound
                    })
                }
                let (start, end) = (corner(false), corner(true))
                guard let part = SpaceCurveSampler.cubePart(from: start, to: end) else { continue }
                path.addLines([part.lowerBound, part.upperBound].map {
                    projection.project(unit: start + $0 * (end - start)).point
                })
            }
        }
        context.strokeRange(path, color: markerColor)
    }

    private func drawTrace(_ tracer: SpaceTracer, in context: GraphicsContext, visibleSize: CGSize) {
        guard let trace, let traced = tracer.point(for: trace, in: functions),
              let function = functions.first(where: { $0.id == trace.functionID }) else { return }
        let center = tracer.projection.screenPoint(traced.point)
        guard center.isFinite else { return }
        let scale = tracer.projection.mathScale
        let values = traced.inputs + SpaceAxis.allCases.map { ($0.name, traced.point[$0]) }
        let label = values.map { "\($0.name) = \(CurveAnalyzer.formatted($0.value, scale: scale))" }
        context.drawDot(at: center, radius: 6, color: function.color)
        context.drawPopup(
            label.joined(separator: "\n"), at: center, color: function.color, visibleSize: visibleSize
        )
    }
}

/// Where one step goes that turns the 3D graph or moves a picture, from the menu, a key or VoiceOver.
enum ArrowDirection: CaseIterable {
    case left, right, up, down

    var turnCommand: AppCommand {
        switch self {
        case .left: .turnLeft
        case .right: .turnRight
        case .up: .turnUp
        case .down: .turnDown
        }
    }

    var key: KeyEquivalent {
        switch self {
        case .left: .leftArrow
        case .right: .rightArrow
        case .up: .upArrow
        case .down: .downArrow
        }
    }

    /// On screen, where y goes down.
    func offset(_ distance: Double) -> CGSize {
        switch self {
        case .left: CGSize(width: -distance, height: 0)
        case .right: CGSize(width: distance, height: 0)
        case .up: CGSize(width: 0, height: -distance)
        case .down: CGSize(width: 0, height: distance)
        }
    }
}

extension SpaceDirection {
    /// The front moves in the direction of the arrow, as when dragging it.
    mutating func turn(_ direction: ArrowDirection) {
        let angles = direction.offset(.pi / 12)
        turn(right: angles.width, up: angles.height)
    }
}

#Preview {
    @Previewable @State var viewport = SpaceViewport()
    SpaceGraphView(functions: [], viewport: $viewport)
}
