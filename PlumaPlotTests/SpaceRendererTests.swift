import AppKit
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized) struct SpaceRendererTests {
    private static let size = CGSize(width: 300, height: 250)
    private static let blue = SIMD4<Float>(0, 0, 1, 1), red = SIMD4<Float>(1, 0, 0, 1)

    private func item(
        _ text: String, _ color: SIMD4<Float>, thickness: Double = 2
    ) throws -> SpacePicture.Item {
        SpacePicture.Item(
            statement: try spaceStatement(text), mesh: try mesh(text),
            points: PlottedFunction(text, dimensions: .three).spacePoints, color: color, thickness: thickness,
            lineStyle: .solid
        )
    }

    private func picture(
        _ items: [SpacePicture.Item], from direction: SpaceDirection = .above, isGridShown: Bool = false,
        isSurfaceGridShown: Bool = false, isOrthographic: Bool = false,
        highlights: [[SpacePoint]] = []
    ) -> SpacePicture {
        let viewport = SpaceViewport(direction: direction, isOrthographic: isOrthographic)
        return SpacePicture(
            projection: SpaceProjection(viewport: viewport, size: Self.size), size: Self.size, displayScale: 2,
            items: items, highlights: highlights, isGridShown: isGridShown,
            isSurfaceGridShown: isSurfaceGridShown,
            background: SIMD4(1, 1, 1, 1), foreground: SIMD4(0, 0, 0, 1)
        )
    }

    /// The color at a place in space, from 0 to 1.
    private func color(of picture: SpacePicture, at place: SpacePoint) async throws -> SIMD3<Double> {
        let renderer = SpaceRenderer(pipelines: try #require(await SpacePipelines.load()))
        let image = try #require(renderer.image(of: picture))
        #expect(image.width == 600 && image.height == 500)
        let point = picture.projection.screenPoint(place)
        let pixel = try image.pixels()[Int(point.y * 2) * 600 + Int(point.x * 2)]
        return SIMD3(Double(pixel >> 16 & 0xFF), Double(pixel >> 8 & 0xFF), Double(pixel & 0xFF)) / 255
    }

    /// Between the lines on them.
    private static let place = SpacePoint(1.4, 1.6, 0)

    @Test func surfacesHaveTheirColor() async throws {
        let blue = try await color(of: picture([try item("z = 0", Self.blue)]), at: Self.place)
        #expect(blue.z > 0.5 && blue.x < 0.45, "\(blue)")
        #expect(try await color(of: picture([]), at: Self.place) == SIMD3(1, 1, 1))
    }

    /// Whichever comes first in the list.
    @Test(arguments: [false, true]) func closerSurfacesHideOthers(isOrthographic: Bool) async throws {
        let low = try item("z = -1 + 0x", Self.blue), high = try item("z = 1 + 0x", Self.red)
        for items in [[low, high], [high, low]] {
            let top = try await color(of: picture(items, isOrthographic: isOrthographic), at: Self.place)
            #expect(top.x > top.z + 0.3)
        }
    }

    /// It has no width there without perspective.
    @Test(arguments: ["z = 0x", "x^2/5 - 1", "(u, v, 0)", "z^3 = 0"])
    func surfacesAreSeenFromTheirEdge(text: String) async throws {
        let item = try item(text, Self.blue), z = text.hasPrefix("x") ? -1.0 : 0
        let shown = try await color(
            of: picture([item], from: .front, isOrthographic: true), at: SpacePoint(0, 0, z)
        )
        #expect(shown.z > shown.x + 0.2, "\(shown)")
    }

    @Test func solidsAreSeenThrough() async throws {
        let ball = try item("x^2 + y^2 + (z - 3)^2 < 4", Self.red), plane = try item("z = 0", Self.blue)
        let alone = try await color(of: picture([plane]), at: Self.place)
        let both = try await color(of: picture([ball, plane]), at: Self.place)
        #expect(both.x > alone.x + 0.1 && both.z > 0.2, "\(alone) \(both)")
    }

    @Test func curvesPointsAndHighlightsAreDrawn() async throws {
        for text in ["(t, 1, 1)", "(1, 1, 1)"] {
            let shown = try await color(
                of: picture([try item(text, Self.red, thickness: 8)]), at: SpacePoint(1, 1, 1)
            )
            #expect(shown.x > shown.y + 0.3, "\(text) \(shown)")
        }
        let line = [SpacePoint(-0.5, 0.2, 0.2), SpacePoint(0.5, 0.2, 0.2)]
        let shown = try await color(
            of: picture([try item("z = 0", Self.blue)], highlights: [line]), at: SpacePoint(0.6, 1, 1)
        )
        #expect(shown.max() < 0.3, "\(shown)")
    }

    /// On the line at zero, and at a place without one.
    @Test(arguments: ["z = 0x", "x^2 + y^2 + (z + 10)^2 = 100", "(u, v, 0)", "z < 0"])
    func surfacesCanHaveAGrid(text: String) async throws {
        let item = try item(text, Self.blue, thickness: 4)
        let line = SpacePoint(0, 1.5, 0), between = SpacePoint(1.5, 1.5, 0)
        for (isShown, isDifferent) in [(false, false), (true, true)] {
            let picture = picture([item], isSurfaceGridShown: isShown)
            let change = try await color(of: picture, at: line) - color(of: picture, at: between)
            #expect((abs(change.x) + abs(change.y) + abs(change.z) > 0.15) == isDifferent, "\(change)")
        }
    }

    @Test func gridCanBeHidden() async throws {
        let place = SpacePoint(0, 2, 0)
        #expect(try await color(of: picture([]), at: place) == SIMD3(1, 1, 1))
        // The y axis.
        #expect(try await color(of: picture([], isGridShown: true), at: place).max() < 0.98)
    }

    /// The part of the view that isn't visited by tests otherwise, as their windows can't be seen.
    @Test func layerDraws() async throws {
        let pipelines = try #require(await SpacePipelines.load())
        let layer = SpacePictureView.PictureLayer(renderer: SpaceRenderer(pipelines: pipelines))
        #expect(!layer.drawPicture())
        for _ in 0..<5 {
            layer.picture = picture([try item("x^2 + y^2 - 2", Self.blue)], isGridShown: true)
            #expect(layer.drawPicture())
        }
        #expect(layer.drawableSize == CGSize(width: 600, height: 500))
    }

    /// The way AppKit asks for a picture, which isn't `updateLayer` for a layer that the view makes itself.
    @Test func viewDrawsWhenAsked() async throws {
        let view = SpacePictureView.MetalView(pipelines: try #require(await SpacePipelines.load()))
        view.metalLayer.picture = picture([try item("x + y", Self.blue)])
        view.metalLayer.setNeedsDisplay()
        view.metalLayer.displayIfNeeded()
        // Nobody can see it.
        #expect(view.metalLayer.drawableSize == .zero)

        view.isSeen = { true }
        view.metalLayer.setNeedsDisplay()
        view.metalLayer.displayIfNeeded()
        #expect(view.metalLayer.drawableSize == CGSize(width: 600, height: 500))
    }
}
