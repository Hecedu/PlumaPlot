//
//  GraphInput.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// Reports mouse and trackpad input over the graph or a fractal, where the marked point takes the place
/// of a curve. SwiftUI has no scroll wheel events.
struct GraphInput: NSViewRepresentable {
    var onPan: (CGSize) -> Void = { _ in }
    /// Called with a zoom factor and the pointer's location.
    var onZoom: (Double, CGPoint) -> Void = { _, _ in }
    /// Called instead for lines of a mouse wheel, which are visible jumps. Missing to treat them alike.
    var onZoomStep: ((Double, CGPoint) -> Void)?
    /// Called instead of `onPan` with Shift. Missing to treat both alike.
    var onMove: ((CGSize) -> Void)?
    /// Called with the angle two fingers turn on the trackpad, in radians and counterclockwise, and the
    /// pointer's location.
    var onRotate: (Double, CGPoint) -> Void = { _, _ in }
    /// Called with the pointer's location when the fingers are lifted.
    var onRotateEnd: (CGPoint) -> Void = { _ in }
    /// Called when the mouse is released, unless it was tracing.
    var onPanEnd: () -> Void = {}
    var isOnCurve: (CGPoint) -> Bool = { _ in false }
    /// Called when the mouse is pressed. Returns whether there is a curve to trace; if not, dragging
    /// pans.
    var onTraceStart: (CGPoint) -> Bool = { _ in false }
    /// Called instead when the mouse is pressed with Command. Returns whether something is there now, to
    /// be traced; if not, it is like without Command.
    var onPlace: (CGPoint) -> Bool = { _ in false }
    var onTrace: (CGPoint) -> Void = { _ in }
    var onTraceEnd: () -> Void = {}
    /// Shown away from curves.
    var cursor = NSCursor.openHand
    /// Shown on curves.
    var curveCursor = NSCursor.pointingHand
    /// Shown while tracing.
    var traceCursor = NSCursor.pointingHand
    /// Whether holding the mouse after a double-click zooms in at the pointer, or out with Option.
    var zoomsWhileHolding = false
    @AppStorage(AppSettings.zoomSpeed) private var zoomSpeed

    func makeNSView(context: Context) -> InputView { InputView() }

    func updateNSView(_ view: InputView, context: Context) {
        view.input = self
        view.zoomSpeed = zoomSpeed.clamped(to: AppSettings.zoomSpeedRange)
    }

    final class InputView: NSView {
        var input = GraphInput() {
            didSet { if input.cursor != oldValue.cursor { window?.invalidateCursorRects(for: self) } }
        }

        /// Multiplies how far scrolling zooms.
        var zoomSpeed = 1.0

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
            addCursorRect(graph, cursor: isOverCurve ? input.curveCursor : input.cursor)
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
            isOverCurve = input.isOnCurve(location(of: event))
        }

        override func mouseDown(with event: NSEvent) {
            // Clicking the graph ends text editing in the sidebar.
            window?.makeFirstResponder(nil)
            isMovingWindow = windowDragArea.contains(location(of: event))
            if isMovingWindow {
                window?.performDrag(with: event)
                return
            }
            let isPlaced = event.modifierFlags.contains(.command) && input.onPlace(location(of: event))
            if !isPlaced, input.zoomsWhileHolding, event.clickCount > 1 {
                startZooming(with: event)
                return
            }
            isTracing = isPlaced || input.onTraceStart(location(of: event))
            (isTracing ? input.traceCursor : .closedHand).push()
        }

        override func mouseDragged(with event: NSEvent) {
            if isMovingWindow { return }
            let location = location(of: event)
            if holdZoom != nil {
                holdZoom?.pointer = location
                return
            }
            if isTracing {
                input.onTrace(location)
            } else {
                let pan = event.modifierFlags.contains(.shift) ? input.onMove ?? input.onPan : input.onPan
                pan(CGSize(width: event.deltaX, height: event.deltaY))
            }
        }

        override func mouseUp(with event: NSEvent) {
            if isMovingWindow { return }
            NSCursor.pop()
            if holdZoom != nil {
                stopZooming()
                return
            }
            if isTracing { input.onTraceEnd() } else { input.onPanEnd() }
            isTracing = false
        }

        // MARK: Zooming by holding the mouse

        private func startZooming(with event: NSEvent) {
            stopZooming()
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
            input.onZoom(exp2(holdZoom.direction * Self.holdZoomSpeed * seconds), holdZoom.pointer)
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
            let factor = exp(event.scrollingDeltaY * (isPrecise ? 0.005 : 0.1) * zoomSpeed)
            let zoom = isPrecise ? input.onZoom : input.onZoomStep ?? input.onZoom
            zoom(factor, location(of: event))
        }

        override func magnify(with event: NSEvent) {
            input.onZoom(1 + event.magnification, location(of: event))
        }

        override func rotate(with event: NSEvent) {
            let location = location(of: event)
            if event.rotation != 0 { input.onRotate(Double(event.rotation) * .pi / 180, location) }
            if !event.phase.isDisjoint(with: [.ended, .cancelled]) { input.onRotateEnd(location) }
        }

        private func location(of event: NSEvent) -> CGPoint {
            convert(event.locationInWindow, from: nil)
        }
    }
}
