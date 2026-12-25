//
//  GraphInput.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// Reports mouse and trackpad input over the graph or a fractal, where the marked point takes the place
/// of a curve. SwiftUI has no scroll wheel events.
struct GraphInput: NSViewRepresentable {
    let onPan: (CGSize) -> Void
    /// Called with a zoom factor and the pointer's location.
    let onZoom: (Double, CGPoint) -> Void
    /// Called instead for lines of a mouse wheel, which are visible jumps. Missing to treat them alike.
    var onZoomStep: ((Double, CGPoint) -> Void)?
    /// Called when the mouse is released, unless it was tracing.
    var onPanEnd: () -> Void = {}
    var isOnCurve: (CGPoint) -> Bool = { _ in false }
    /// Called when the mouse is pressed. Returns whether there is a curve to trace; if not, dragging
    /// pans.
    var onTraceStart: (CGPoint) -> Bool = { _ in false }
    var onTrace: (CGPoint) -> Void = { _ in }
    var onTraceEnd: () -> Void = {}
    /// Called when the mouse is released where it was pressed, unless that was on a curve.
    var onClick: (CGPoint) -> Void = { _ in }
    /// Shown away from curves.
    var cursor = NSCursor.openHand
    /// Shown on curves.
    var curveCursor = NSCursor.pointingHand
    /// Shown while tracing.
    var traceCursor = NSCursor.pointingHand
    /// Whether holding the mouse after a double-click zooms in at the pointer, or out with Option.
    var zoomsWhileHolding = false
    /// Called before that zooms, after `onClick` for the first click.
    var onHoldZoomStart: () -> Void = {}

    func makeNSView(context: Context) -> InputView {
        InputView()
    }

    func updateNSView(_ view: InputView, context: Context) {
        view.onPan = onPan
        view.onZoom = onZoom
        view.onZoomStep = onZoomStep
        view.onPanEnd = onPanEnd
        view.isOnCurve = isOnCurve
        view.onTraceStart = onTraceStart
        view.onTrace = onTrace
        view.onTraceEnd = onTraceEnd
        view.onClick = onClick
        view.cursor = cursor
        view.curveCursor = curveCursor
        view.traceCursor = traceCursor
        view.zoomsWhileHolding = zoomsWhileHolding
        view.onHoldZoomStart = onHoldZoomStart
    }

    final class InputView: NSView {
        var onPan: (CGSize) -> Void = { _ in }
        var onZoom: (Double, CGPoint) -> Void = { _, _ in }
        var onZoomStep: ((Double, CGPoint) -> Void)?
        var onPanEnd: () -> Void = {}
        var isOnCurve: (CGPoint) -> Bool = { _ in false }
        var onTraceStart: (CGPoint) -> Bool = { _ in false }
        var onTrace: (CGPoint) -> Void = { _ in }
        var onTraceEnd: () -> Void = {}
        var onClick: (CGPoint) -> Void = { _ in }
        var cursor = NSCursor.openHand {
            didSet { if cursor != oldValue { window?.invalidateCursorRects(for: self) } }
        }
        var curveCursor = NSCursor.pointingHand
        var traceCursor = NSCursor.pointingHand

        var zoomsWhileHolding = false
        var onHoldZoomStart: () -> Void = {}

        /// How often the scale doubles in a second of holding the mouse.
        private static let holdZoomSpeed = 2.0
        private var holdZoom: HoldZoom?

        private struct HoldZoom {
            /// 1 to zoom in, and -1 to zoom out.
            let direction: Double
            var pointer: CGPoint
            /// Missing without a window.
            var displayLink: CADisplayLink?
            var lastFrame: CFTimeInterval?
        }

        /// How far the mouse may move during a click, as a hand is never quite still.
        private static let clickDistance = 3.0
        /// Where the mouse was pressed, unless it has moved further than that since.
        private var clickStart: CGPoint?
        private var isMovingWindow = false
        private var isTracing = false
        private var isOverCurve = false {
            didSet { if isOverCurve != oldValue { window?.invalidateCursorRects(for: self) } }
        }

        /// Matches SwiftUI's top-left origin.
        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        /// The part next to the window's buttons, which moves the window in place of a title bar.
        private var windowDragArea: CGRect {
            guard let window else { return .zero }
            let height = convert(window.contentLayoutRect, from: nil).minY
            return CGRect(x: 0, y: 0, width: bounds.width, height: max(0, height))
        }

        override func resetCursorRects() {
            let graph = bounds.divided(atDistance: windowDragArea.height, from: .minYEdge).remainder
            addCursorRect(graph, cursor: isOverCurve ? curveCursor : cursor)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            guard trackingAreas.isEmpty else { return }
            // Keeps up with the view's size by itself.
            addTrackingArea(NSTrackingArea(
                rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self
            ))
        }

        override func mouseMoved(with event: NSEvent) {
            isOverCurve = isOnCurve(location(of: event))
        }

        override func mouseDown(with event: NSEvent) {
            // Clicking the graph ends text editing in the sidebar.
            window?.makeFirstResponder(nil)
            isMovingWindow = windowDragArea.contains(location(of: event))
            if isMovingWindow {
                window?.performDrag(with: event)
                return
            }
            if zoomsWhileHolding, event.clickCount > 1 {
                startZooming(with: event)
                return
            }
            isTracing = onTraceStart(location(of: event))
            clickStart = isTracing ? nil : location(of: event)
            (isTracing ? traceCursor : .closedHand).push()
        }

        override func mouseDragged(with event: NSEvent) {
            if isMovingWindow { return }
            let location = location(of: event)
            if holdZoom != nil {
                holdZoom?.pointer = location
                return
            }
            if let start = clickStart,
               hypot(location.x - start.x, location.y - start.y) > Self.clickDistance {
                clickStart = nil
            }
            if isTracing {
                onTrace(location)
            } else {
                onPan(CGSize(width: event.deltaX, height: event.deltaY))
            }
        }

        override func mouseUp(with event: NSEvent) {
            if isMovingWindow { return }
            NSCursor.pop()
            if holdZoom != nil {
                stopZooming()
                return
            }
            if isTracing { onTraceEnd() } else { onPanEnd() }
            isTracing = false
            if let clickStart { onClick(clickStart) }
            clickStart = nil
        }

        // MARK: Zooming by holding the mouse

        private func startZooming(with event: NSEvent) {
            stopZooming()
            onHoldZoomStart()
            let isZoomingOut = event.modifierFlags.contains(.option)
            (isZoomingOut ? NSCursor.zoomOut : .zoomIn).push()
            holdZoom = HoldZoom(
                direction: isZoomingOut ? -1 : 1, pointer: location(of: event),
                displayLink: window == nil
                    ? nil : displayLink(target: self, selector: #selector(drawNextFrame))
            )
            // Keeps going while the mouse is dragged.
            holdZoom?.displayLink?.add(to: .main, forMode: .common)
        }

        private func stopZooming() {
            holdZoom?.displayLink?.invalidate()
            holdZoom = nil
        }

        @objc private func drawNextFrame(_ link: CADisplayLink) {
            let previous = holdZoom?.lastFrame ?? link.timestamp
            holdZoom?.lastFrame = link.targetTimestamp
            // Without a jump after the app was busy.
            continueZooming(for: min(link.targetTimestamp - previous, 0.1))
        }

        func continueZooming(for seconds: Double) {
            guard let holdZoom else { return }
            onZoom(exp2(holdZoom.direction * Self.holdZoomSpeed * seconds), holdZoom.pointer)
        }

        /// The view may go away with the mouse still pressed, such as when switching modes.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { stopZooming() }
        }

        override func scrollWheel(with event: NSEvent) {
            // Always zooms. Panning for trackpads only isn't reliable, because apps that smooth
            // the mouse wheel send events that look like a trackpad's.
            // Precise deltas are in points, others in lines.
            let isPrecise = event.hasPreciseScrollingDeltas
            let factor = exp(event.scrollingDeltaY * (isPrecise ? 0.005 : 0.1))
            let zoom = isPrecise ? onZoom : onZoomStep ?? onZoom
            zoom(factor, location(of: event))
        }

        override func magnify(with event: NSEvent) {
            onZoom(1 + event.magnification, location(of: event))
        }

        private func location(of event: NSEvent) -> CGPoint {
            convert(event.locationInWindow, from: nil)
        }
    }
}
