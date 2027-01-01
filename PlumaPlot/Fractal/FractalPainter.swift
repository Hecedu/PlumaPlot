//
//  FractalPainter.swift
//  PlumaPlot
//

import CoreGraphics
import Dispatch
import Observation

/// Keeps pictures up to date without blocking the interface. Slow ones appear roughly at first.
@Observable final class FractalPainter {
    private(set) var layers = FractalLayers()
    /// What was shown before a jump, until it has faded.
    private(set) var old: Old?

    struct Old {
        let id: Int
        let layers: FractalLayers
        let viewport: GraphViewport
    }

    /// Whether there is something to show in place of the old picture.
    var isReadyToFade: Bool { old != nil && !layers.isEmpty }

    /// Whether the view gets moved, which takes more than what is visible.
    private let isExplorable: Bool
    /// Short enough to wait for the sharp picture without showing the rough one.
    private let quickDuration: Duration
    /// Short enough to finish a sharp picture that the view has moved away from. The rough one has
    /// enough around it until then.
    private let worthFinishingDuration: Duration
    /// How long to wait for a picture that is no longer wanted. Zoomed in far, even a rough one can take
    /// many seconds, and the view would seem stuck.
    private let patience: Duration

    @ObservationIgnored private var wanted: FractalRequest?
    @ObservationIgnored private(set) var isPainting = false
    @ObservationIgnored private var calculation: Calculation?

    private struct Calculation {
        /// When it is worth finishing once something else is wanted.
        enum Worth { case always, whileLookingAlike, never }

        let request: FractalRequest
        let task: Task<CGImage?, Never>
        let worth: Worth
        /// When it takes too long.
        let deadline: ContinuousClock.Instant

        func isWorthFinishing(for wanted: FractalRequest) -> Bool {
            // It may still be the first new picture in a while.
            if ContinuousClock.now >= deadline, !request.isStillUseful(for: wanted) { return false }
            return switch worth {
            case .always: true
            case .whileLookingAlike: request.looksLike(wanted)
            case .never: false
            }
        }
    }

    init(
        isExplorable: Bool = false, quickDuration: Duration = .milliseconds(40),
        worthFinishingDuration: Duration = .milliseconds(200), patience: Duration = .milliseconds(500)
    ) {
        self.isExplorable = isExplorable
        self.quickDuration = quickDuration
        self.worthFinishingDuration = worthFinishingDuration
        self.patience = patience
    }

    /// - Parameter viewport: What was visible until now, if this is a jump to somewhere else. The
    ///   picture there stays as `old`.
    func paint(_ request: FractalRequest, leaving viewport: GraphViewport? = nil) {
        guard request != wanted else { return }
        wanted = request
        if let viewport { leave(viewport) }
        if let calculation, viewport != nil || !calculation.isWorthFinishing(for: request) {
            calculation.task.cancel()
        }
        if !isPainting {
            isPainting = true
            Task { await paintWanted() }
        }
    }

    private func leave(_ viewport: GraphViewport) {
        // Otherwise the last jump has nothing to show yet, and the picture from before it stays.
        guard !layers.isEmpty else { return }
        old = Old(id: (old?.id ?? 0) + 1, layers: layers, viewport: viewport)
        layers = FractalLayers()
    }

    /// Does nothing if there has been another jump since.
    func dropOld(_ id: Int) {
        if old?.id == id { old = nil }
    }

    /// Drops what is being calculated, for when nobody is looking anymore.
    func stop() {
        wanted = nil
        old = nil
        calculation?.task.cancel()
    }

    /// Finishes the rough picture of a request, so there is something new to see even if requests come
    /// in faster than that. Not if it takes long and has become useless.
    private func paintWanted() async {
        defer { isPainting = false }
        while let request = wanted {
            // Otherwise it can wait until the view rests.
            if isExplorable, !layers.isEmpty, layers.matches(request),
               !layers.backdropHasRoom(for: request) {
                guard await paintBackdrop(of: request) else { continue }
            }

            let widening = isExplorable ? FractalLayers.roughWidening : 1
            let start = ContinuousClock.now
            let (rough, isStopped) = await calculate(
                request.enlarged(by: widening), blockSize: FractalLayers.roughBlockSize, worth: .always
            )
            if isStopped { continue }
            // How many times the points the sharp one has.
            let pointRatio = Double(FractalLayers.roughBlockSize * FractalLayers.roughBlockSize)
                / (widening * widening)
            let sharpDuration = (ContinuousClock.now - start) * pointRatio
            let isQuick = sharpDuration < quickDuration

            // Only shown along with the sharp one if that is quick, unless it goes behind another.
            let isRoughLater = isQuick && (layers.sharp == nil || !layers.matches(request))
            if let rough, !isRoughLater { layers.add(rough) }
            let isWorthFinishing = sharpDuration < worthFinishingDuration
                && wanted.map(request.looksLike) == true
            guard isQuick || isWorthFinishing || request == wanted else { continue }

            let (sharp, isCancelled) = await calculate(
                request, blockSize: 1,
                worth: isQuick ? .always : isWorthFinishing ? .whileLookingAlike : .never
            )
            if let sharp {
                var layers = layers
                if let rough, isRoughLater, isExplorable { layers.add(rough) }
                layers.add(sharp)
                self.layers = layers
            }
            // It may have been dropped for another request that is already gone again.
            guard request == wanted, !isCancelled else { continue }
            if isExplorable, layers.backdrop?.request.viewport != request.viewport {
                _ = await paintBackdrop(of: request)
            }
            if request == wanted { return }
        }
    }

    /// Returns whether it was finished.
    private func paintBackdrop(of request: FractalRequest) async -> Bool {
        let (backdrop, isCancelled) = await calculate(
            request.enlarged(by: FractalLayers.backdropWidening),
            blockSize: FractalLayers.backdropBlockSize, worth: .whileLookingAlike
        )
        if let backdrop { layers.add(backdrop) }
        return !isCancelled
    }

    /// Without a picture if it is cancelled.
    private func calculate(
        _ request: FractalRequest, blockSize: Int, worth: Calculation.Worth
    ) async -> (layer: FractalLayer?, isCancelled: Bool) {
        let task = Task { await FractalRenderer.image(for: request, blockSize: blockSize) }
        calculation = Calculation(
            request: request, task: task, worth: worth, deadline: .now + patience
        )
        let goal = wanted
        // In case nothing else is wanted after the deadline. A sleeping task could only wake up once one
        // of the threads that calculate pictures is free.
        let reminder = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let wanted = self.wanted, wanted != goal,
                      self.calculation?.isWorthFinishing(for: wanted) == false else { return }
                task.cancel()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (patience / .seconds(1)), execute: reminder)
        let image = await task.value
        reminder.cancel()
        calculation = nil
        guard !task.isCancelled else { return (nil, true) }
        return (
            image.map { FractalLayer(image: $0, request: request, blockSize: blockSize) }, false
        )
    }
}
