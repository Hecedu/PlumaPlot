//
//  ViewCube.swift
//  PlumaPlot
//

import SwiftUI
import simd

/// A side, edge or corner of the view cube: where it is along each axis, as −1, 0 or 1.
nonisolated struct ViewCubePart: Hashable {
    let x: Int
    let y: Int
    let z: Int

    static let top = Self(x: 0, y: 0, z: 1), bottom = Self(x: 0, y: 0, z: -1)
    static let front = Self(x: 0, y: -1, z: 0), back = Self(x: 0, y: 1, z: 0)
    static let right = Self(x: 1, y: 0, z: 0), left = Self(x: -1, y: 0, z: 0)
    static let sides = [top, bottom, front, back, right, left]

    /// From the middle of the cube.
    var place: SpacePoint { SpacePoint(Double(x), Double(y), Double(z)) }

    /// Such as “Top” or “Top Front Right”.
    var name: String {
        [z > 0 ? "Top" : z < 0 ? "Bottom" : nil, y > 0 ? "Back" : y < 0 ? "Front" : nil,
         x > 0 ? "Right" : x < 0 ? "Left" : nil].compactMap(\.self).joined(separator: " ")
    }

    /// Looks straight at it. The top and bottom have x to the right, like the 2D graph.
    var direction: SpaceDirection {
        guard x != 0 || y != 0 else { return SpaceDirection(yaw: -.pi / 2, pitch: Double(z) * .pi / 2) }
        return SpaceDirection(
            yaw: atan2(Double(y), Double(x)), pitch: atan2(Double(z), hypot(Double(x), Double(y)))
        )
    }
}

nonisolated extension ViewCubePart {
    /// The part that is seen most directly.
    init(facing direction: SpaceDirection) {
        // Where edges and corners become closer than sides.
        self.init(at: direction.towardsViewer / abs(direction.towardsViewer).max(), border: 0.42)
    }

    /// The part at a place on the surface of the cube. Edges and corners are as wide as the rest from `border`.
    init(at place: SpacePoint, border: Double) {
        func part(_ value: Double) -> Int { value > border ? 1 : value < -border ? -1 : 0 }
        self.init(x: part(place.x), y: part(place.y), z: part(place.z))
    }
}

/// Where the parts of the view cube are on screen, which is turned like the graph.
nonisolated struct ViewCubeLayout {
    /// With space for the names of the axes.
    static let size = CGSize(width: 120, height: 120)
    /// Where edges and corners begin.
    static let border = 0.55
    /// How far the axes go, along the edges from the corner they share.
    private static let axisEnd = 1.2

    let projection: SpaceProjection

    init(viewport: SpaceViewport) {
        var cube = SpaceViewport()
        cube.direction = viewport.direction
        cube.isOrthographic = viewport.isOrthographic
        projection = SpaceProjection(viewport: cube, size: Self.size, margin: 16)
    }

    func isVisible(_ side: ViewCubePart) -> Bool {
        dot(-projection.ray(through: side.place).direction, side.place) > 1e-6
    }

    /// The part under the pointer.
    func part(at location: CGPoint) -> ViewCubePart? {
        let ray = projection.ray(at: location)
        let inside = (-Double.infinity ... .infinity).part(from: ray.start, changingBy: ray.direction)
        return inside.map { ViewCubePart(at: ray.point(at: $0.lowerBound), border: Self.border) }
    }

    /// A rectangle on a side, from its middle to the right and up.
    private func rectangle(on side: ViewCubePart, x: ClosedRange<Double>, y: ClosedRange<Double>) -> Path {
        let (right, up) = (side.direction.right, side.direction.up)
        let corners = [
            (x.lowerBound, y.lowerBound), (x.upperBound, y.lowerBound), (x.upperBound, y.upperBound),
            (x.lowerBound, y.upperBound),
        ]
        return Path { path in
            path.addLines(corners.map { projection.project(unit: side.place + $0 * right + $1 * up).point })
            path.closeSubpath()
        }
    }

    func outline(of side: ViewCubePart) -> Path { rectangle(on: side, x: -1...1, y: -1...1) }

    /// All of the cube, which is what can be clicked.
    var outline: Path {
        ViewCubePart.sides.filter(isVisible).reduce(into: Path()) { $0.addPath(outline(of: $1)) }
    }

    /// What a part covers of the sides that can be seen.
    func highlight(of part: ViewCubePart) -> Path {
        ViewCubePart.sides.filter { side in
            // It is on this side.
            isVisible(side) && dot(side.place, part.place) == 1
        }.reduce(into: Path()) { result, side in
            func range(along axis: SpacePoint) -> ClosedRange<Double> {
                let place = dot(axis, part.place).rounded(), border = Self.border
                return place > 0 ? border...1 : place < 0 ? -1 ... -border : -border...border
            }
            result.addPath(rectangle(
                on: side, x: range(along: side.direction.right), y: range(along: side.direction.up)
            ))
        }
    }

    /// Puts something drawn around zero on a side, with as many points per unit as in the middle of the cube.
    func transform(onto side: ViewCubePart) -> CGAffineTransform {
        let (right, up) = (side.direction.right, side.direction.up)
        let center = projection.project(unit: side.place).point
        // Small steps, as perspective isn't the same everywhere.
        let step = 0.1, points = step * projection.scale
        let x = projection.project(unit: side.place + step * right).point
        let y = projection.project(unit: side.place - step * up).point
        return CGAffineTransform(
            a: (x.x - center.x) / points, b: (x.y - center.y) / points,
            c: (y.x - center.x) / points, d: (y.y - center.y) / points, tx: center.x, ty: center.y
        )
    }

    struct Axis {
        let axis: SpaceAxis
        let start: CGPoint
        let end: CGPoint
        /// Where the middle of its name is, next to the cube. Missing if the cube is in front of it.
        let name: CGPoint?
        /// Whether it is behind the cube.
        let isHidden: Bool
    }

    /// Those that don't point straight at the viewer.
    var axes: [Axis] {
        let outline = outline
        return SpaceAxis.allCases.compactMap { axis in
            let corner = SpacePoint(repeating: -1)
            let start = projection.project(unit: corner).point
            let tip = projection.project(unit: corner.replacing(axis, with: Self.axisEnd)).point
            let length = start.distance(to: tip)
            guard length > 14 else { return nil }
            let hidesIt = [axis.others.first, axis.others.second].allSatisfy {
                !isVisible(ViewCubePart(at: -$0.direction, border: 0.5))
            }
            // Those behind the cube can need some more space.
            let name = (hidesIt ? [6.0, 8, 10] : [6]).lazy.map { gap in
                start.moved(towards: tip, by: 1 + gap / length)
            }.first { name in
                !hidesIt || ![-4.0, 4].contains { x in
                    [-4.0, 4].contains { outline.contains(CGPoint(x: name.x + x, y: name.y + $0)) }
                }
            }
            return Axis(axis: axis, start: start, end: tip, name: name, isHidden: hidesIt)
        }
    }
}

/// A cube that is turned like the 3D graph. Clicking a part of it looks from there, and dragging it turns the
/// graph.
struct ViewCube: View {
    let viewport: SpaceViewport
    let onChoose: (SpaceDirection) -> Void
    /// Called with how far the mouse moved.
    let onTurn: (CGSize) -> Void

    /// Dragging the cube turns it faster than the graph, as it is smaller.
    private static let turnSpeed = 1.8

    @State private var hoveredPart: ViewCubePart?
    /// How far it has been dragged. Missing until it is clear that it isn't a click.
    @State private var translation: CGSize?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        let layout = ViewCubeLayout(viewport: viewport)
        Canvas { context, _ in draw(layout, in: context) }
            .frame(width: ViewCubeLayout.size.width, height: ViewCubeLayout.size.height)
            .contentShape(layout.outline)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location): hoveredPart = layout.part(at: location)
                case .ended: hoveredPart = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let last = translation ?? .zero, new = drag.translation
                        guard translation != nil || hypot(new.width, new.height) > 3 else { return }
                        translation = new
                        onTurn(CGSize(
                            width: Self.turnSpeed * (new.width - last.width),
                            height: Self.turnSpeed * (new.height - last.height)
                        ))
                    }
                    .onEnded { drag in
                        if translation == nil, let part = layout.part(at: drag.startLocation) {
                            onChoose(part.direction)
                        }
                        translation = nil
                    }
            )
            .help("Click a side, edge or corner to look from there, or drag to turn the graph")
            .accessibilityElement()
            .accessibilityLabel("View cube")
            .accessibilityValue(ViewCubePart(facing: viewport.direction).name)
            .accessibilityActions {
                ForEach(ViewCubePart.sides, id: \.self) { side in
                    Button("Look at \(side.name)") { onChoose(side.direction) }
                }
            }
    }

    private func draw(_ layout: ViewCubeLayout, in context: GraphicsContext) {
        let axes = layout.axes, hasIncreasedContrast = contrast == .increased
        for axis in axes where axis.isHidden { draw(axis, in: context) }
        for side in ViewCubePart.sides where layout.isVisible(side) {
            let outline = layout.outline(of: side)
            context.fill(outline, with: .color(color(of: side)))
            context.stroke(
                outline, with: .color(.primary.opacity(hasIncreasedContrast ? 0.9 : 0.3)),
                style: StrokeStyle(lineWidth: 1, lineJoin: .round)
            )
        }
        if let hoveredPart, translation == nil {
            context.fill(layout.highlight(of: hoveredPart), with: .color(.accentColor.opacity(0.45)))
        }
        for side in ViewCubePart.sides where layout.isVisible(side) {
            var context = context
            context.concatenate(layout.transform(onto: side))
            context.draw(
                Text(side.name).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(appearsActive ? .primary : .secondary),
                at: .zero
            )
        }
        for axis in axes where !axis.isHidden { draw(axis, in: context) }
    }

    /// The usual colors of axes, with their names, so the colors aren't needed.
    private func draw(_ axis: ViewCubeLayout.Axis, in context: GraphicsContext) {
        let color: Color = switch axis.axis {
        case .x: .red
        case .y: .green
        case .z: .blue
        }
        context.stroke(
            Path { $0.addLines([axis.start, axis.end]) }, with: .color(color),
            style: StrokeStyle(lineWidth: 2, lineCap: .round)
        )
        guard let name = axis.name else { return }
        context.draw(
            Text(axis.axis.name).font(.system(size: 11, weight: .semibold, design: .serif)).italic()
                .foregroundStyle(.primary),
            at: name
        )
    }

    /// Opaque, as names would be hard to read over the graph. Lit from above and the front.
    private func color(of side: ViewCubePart) -> Color {
        let brightness = side.z > 0 ? 1 : side.y != 0 ? 0.6 : side.x != 0 ? 0.25 : 0
        return colorScheme == .dark
            ? Color(white: 0.24 + 0.12 * brightness) : Color(white: 0.84 + 0.14 * brightness)
    }
}

#Preview {
    @Previewable @State var viewport = SpaceViewport()
    ViewCube(
        viewport: viewport, onChoose: { viewport.direction = $0 }, onTurn: { viewport.turn(by: $0) }
    )
    .padding()
}
