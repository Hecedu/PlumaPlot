import CoreGraphics
import Observation
import Testing
@testable import PlumaPlot

@MainActor struct FractalPainterTests {
    private func request(x: Double, size: CGSize = CGSize(width: 400, height: 300)) -> FractalRequest {
        var viewport = FractalSet.mandelbrot.home(in: size)
        viewport.center(on: CGPoint(x: x, y: 0))
        return FractalRequest(
            set: .mandelbrot, viewport: viewport, size: size, displayScale: 1, steps: 300,
            palette: FractalPalette.all[0]
        )
    }

    private func waitForSharpPicture(of request: FractalRequest, by painter: FractalPainter) async throws {
        while painter.layers.sharp?.request != request {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test(.timeLimit(.minutes(2))) func endsWithTheLastRequest() async throws {
        let painter = FractalPainter()
        for index in 0..<10 { painter.paint(request(x: Double(index) * 0.01)) }
        try await waitForSharpPicture(of: request(x: 0.09), by: painter)

        // Also after it has come to rest.
        painter.paint(request(x: -1))
        try await waitForSharpPicture(of: request(x: -1), by: painter)
    }

    /// Only fails if it gets stuck. Among many other tests, any picture can take a while.
    @Test(.timeLimit(.minutes(2))) func showsPicturesWhileMoving() async throws {
        let painter = FractalPainter()
        var centers: Set<Double> = []
        var index = 0
        while centers.count < 5 {
            index += 1
            painter.paint(request(x: Double(index) * 1e-4))
            try await Task.sleep(for: .milliseconds(3))
            if let sharp = painter.layers.sharp { centers.insert(sharp.request.viewport.center.x) }
        }
    }

    /// Mostly points inside, which take all of the steps. Slow even for the graphics chip.
    private func slowRequest(x: Double = 0) -> FractalRequest {
        let set = FractalSet.julia(c: Complex(re: -0.390541, im: -0.586788))
        let size = CGSize(width: 400, height: 300)
        var viewport = set.home(in: size)
        viewport.zoom(by: 30)
        viewport.center(on: CGPoint(x: x, y: 0))
        return FractalRequest(
            set: set, viewport: viewport, size: size, displayScale: 1, steps: 100_000,
            palette: FractalPalette.all[0]
        )
    }

    /// Does something as soon as there is another picture. Looking for it now and then could miss a
    /// rough one while many tests are running.
    private func afterNextPicture(
        by painter: FractalPainter, do action: @escaping @MainActor (FractalLayers) -> Void
    ) {
        withObservationTracking {
            _ = painter.layers
        } onChange: {
            // The picture is about to change.
            Task { @MainActor in action(painter.layers) }
        }
    }

    private func waitForRest(of painter: FractalPainter) async throws {
        while painter.isPainting { try await Task.sleep(for: .milliseconds(5)) }
    }

    @Test(.timeLimit(.minutes(2))) func goingBackStillGetsSharp() async throws {
        _ = await FractalShader.load()
        let painter = FractalPainter()
        afterNextPicture(by: painter) { _ in
            painter.paint(slowRequest(x: 0.001))
            painter.paint(slowRequest())
        }
        painter.paint(slowRequest())
        try await waitForRest(of: painter)
        #expect(painter.layers.sharp?.request == slowRequest())
    }

    @Test(.timeLimit(.minutes(2))) func slowPictureIsRoughFirstAfterAQuickOne() async throws {
        _ = await FractalShader.load()
        let painter = FractalPainter()
        painter.paint(request(x: 0, size: CGSize(width: 40, height: 30)))
        try await waitForRest(of: painter)
        var next: FractalLayers?
        afterNextPicture(by: painter) { next = $0 }
        painter.paint(slowRequest())
        try await waitForRest(of: painter)
        #expect(next?.rough?.request == slowRequest() && next?.sharp == nil)
    }

    @Test(.timeLimit(.minutes(2))) func stoppingDropsThePicture() async throws {
        _ = await FractalShader.load()
        let painter = FractalPainter()
        afterNextPicture(by: painter) { _ in painter.stop() }
        painter.paint(slowRequest())
        try await waitForRest(of: painter)
        #expect(painter.layers.rough != nil && painter.layers.sharp == nil)

        // It can start again.
        painter.paint(slowRequest())
        try await waitForRest(of: painter)
        #expect(painter.layers.sharp?.request == slowRequest())
    }

    @Test(.timeLimit(.minutes(1))) func nothingToDrawOnIsNotTriedForever() async throws {
        let painter = FractalPainter()
        painter.paint(request(x: 0, size: .zero))
        try await waitForRest(of: painter)
        #expect(painter.layers.isEmpty)
    }

    // MARK: Moving

    @Test(.timeLimit(.minutes(2))) func restHasMoreThanTheView() async throws {
        let painter = FractalPainter(isExplorable: true)
        painter.paint(request(x: 0))
        try await waitForRest(of: painter)
        #expect(painter.layers.sharp?.request == request(x: 0))
        #expect(painter.layers.rough?.request == request(x: 0).widened(by: 1.5))
        #expect(painter.layers.backdrop?.request == request(x: 0).widened(by: 4))
    }

    @Test(.timeLimit(.minutes(2))) func smallPicturesHaveOnlyTheView() async throws {
        let painter = FractalPainter()
        painter.paint(request(x: 0))
        try await waitForRest(of: painter)
        #expect(painter.layers.sharp?.request == request(x: 0))
        #expect(painter.layers.backdrop == nil)
        #expect(painter.layers.rough.map { $0.request == request(x: 0) } != false)
    }

    @Test(.timeLimit(.minutes(2))) func viewStaysCoveredWhileMoving() async throws {
        let painter = FractalPainter(isExplorable: true)
        painter.paint(request(x: 0))
        try await waitForRest(of: painter)
        for step in 1...40 {
            let next = request(x: Double(step) * 0.05)
            painter.paint(next)
            let view = CGRect(origin: .zero, size: next.size)
            #expect(painter.layers.visible(at: next.viewport).contains {
                $0.frame(on: next.viewport, in: next.size).contains(view)
            })
            try await Task.sleep(for: .milliseconds(5))
        }
        try await waitForRest(of: painter)
        #expect(painter.layers.sharp?.request == request(x: 2))
        #expect(painter.layers.backdrop?.request.viewport == request(x: 2).viewport)
    }

    /// Would be abandoned each time otherwise, and the view stay rough for as long as it moves.
    @Test(.timeLimit(.minutes(2))) func getsSharpWhileMoving() async throws {
        let painter = FractalPainter(
            isExplorable: true, quickDuration: .zero, finishedDuration: .seconds(600)
        )
        var centers: Set<Double> = []
        var index = 0
        while centers.count < 3 {
            index += 1
            painter.paint(request(x: Double(index) * 1e-4))
            try await Task.sleep(for: .milliseconds(1))
            if let sharp = painter.layers.sharp { centers.insert(sharp.request.viewport.center.x) }
        }
        painter.stop()
    }

    /// As when dragging the point. It would flicker otherwise.
    @Test(.timeLimit(.minutes(2))) func quickPictureIsNeverRoughFirst() async throws {
        let painter = FractalPainter(isExplorable: true, quickDuration: .seconds(600))
        var next = request(x: 0)
        painter.paint(next)
        try await waitForRest(of: painter)
        for step in 1...5 {
            next.set = .julia(c: Complex(re: 0, im: Double(step) / 10))
            var states: [FractalLayers] = []
            afterNextPicture(by: painter) { states.append($0) }
            painter.paint(next)
            try await waitForRest(of: painter)
            #expect(states.first?.sharp?.request == next)
        }
    }

    // MARK: Jumping

    @Test(.timeLimit(.minutes(2))) func jumpKeepsTheOldPictureUntilDropped() async throws {
        let painter = FractalPainter(isExplorable: true)
        let start = request(x: 0), end = request(x: -1)
        painter.paint(start)
        try await waitForRest(of: painter)

        painter.paint(end, leaving: start.viewport)
        let old = try #require(painter.old)
        #expect(old.layers.sharp?.request == start && old.viewport == start.viewport)
        #expect(painter.layers.isEmpty && !painter.isReadyToFade)
        try await waitForRest(of: painter)
        #expect(painter.isReadyToFade && painter.layers.sharp?.request == end)

        // Of an earlier fade.
        painter.dropOld(old.id - 1)
        #expect(painter.old != nil)
        painter.dropOld(old.id)
        #expect(painter.old == nil && painter.layers.sharp?.request == end)
    }

    /// Those would look like a part of the new place.
    @Test(.timeLimit(.minutes(2))) func unfinishedPictureStaysOutOfTheNewPlace() async throws {
        let painter = FractalPainter(
            isExplorable: true, quickDuration: .seconds(600), finishedDuration: .seconds(600)
        )
        painter.paint(request(x: 0))
        try await waitForRest(of: painter)
        for step in 1...10 {
            let moved = request(x: Double(step) * 0.01), place = request(x: -1 - Double(step) * 0.1)
            painter.paint(moved)
            try await Task.sleep(for: .milliseconds(step))
            var states: [FractalLayers] = []
            painter.paint(place, leaving: moved.viewport)
            afterNextPicture(by: painter) { states.append($0) }
            try await waitForRest(of: painter)
            let sharp = states.first?.sharp, rough = states.first?.rough
            #expect(sharp?.request == place && rough?.request.viewport == place.viewport)
        }
    }

    @Test(.timeLimit(.minutes(2))) func jumpToTheSamePlaceChangesNothing() async throws {
        let painter = FractalPainter(isExplorable: true)
        painter.paint(request(x: 0))
        try await waitForRest(of: painter)
        painter.paint(request(x: 0), leaving: request(x: 0).viewport)
        #expect(painter.old == nil && painter.layers.sharp?.request == request(x: 0))
    }
}
