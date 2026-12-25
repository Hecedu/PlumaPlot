//
//  GraphInput.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// Reports mouse and trackpad input over the graph. SwiftUI has no scroll wheel events.
struct GraphInput: NSViewRepresentable {
    let onPan: (CGSize) -> Void
    /// Called with a zoom factor and the pointer's location.
    let onZoom: (Double, CGPoint) -> Void
    let isOnCurve: (CGPoint) -> Bool
    /// Called when the mouse is pressed. Returns whether there is a curve to trace; if not, dragging
    /// pans.
    let onTraceStart: (CGPoint) -> Bool
    let onTrace: (CGPoint) -> Void
    let onTraceEnd: () -> Void

    func makeNSView(context: Context) -> InputView {
        InputView()
    }

    func updateNSView(_ view: InputView, context: Context) {
        view.onPan = onPan
        view.onZoom = onZoom
        view.isOnCurve = isOnCurve
        view.onTraceStart = onTraceStart
        view.onTrace = onTrace
        view.onTraceEnd = onTraceEnd
    }

    final class InputView: NSView {
        var onPan: (CGSize) -> Void = { _ in }
        var onZoom: (Double, CGPoint) -> Void = { _, _ in }
        var isOnCurve: (CGPoint) -> Bool = { _ in false }
        var onTraceStart: (CGPoint) -> Bool = { _ in false }
        var onTrace: (CGPoint) -> Void = { _ in }
        var onTraceEnd: () -> Void = {}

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
            addCursorRect(graph, cursor: isOverCurve ? .pointingHand : .openHand)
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
            isTracing = onTraceStart(location(of: event))
            (isTracing ? NSCursor.pointingHand : .closedHand).push()
        }

        override func mouseDragged(with event: NSEvent) {
            if isMovingWindow { return }
            if isTracing {
                onTrace(location(of: event))
            } else {
                onPan(CGSize(width: event.deltaX, height: event.deltaY))
            }
        }

        override func mouseUp(with event: NSEvent) {
            if isMovingWindow { return }
            NSCursor.pop()
            if isTracing { onTraceEnd() }
            isTracing = false
        }

        override func scrollWheel(with event: NSEvent) {
            // Always zooms. Panning for trackpads only isn't reliable, because apps that smooth
            // the mouse wheel send events that look like a trackpad's.
            // Precise deltas are in points, others in lines.
            let speed = event.hasPreciseScrollingDeltas ? 0.005 : 0.1
            onZoom(exp(event.scrollingDeltaY * speed), location(of: event))
        }

        override func magnify(with event: NSEvent) {
            onZoom(1 + event.magnification, location(of: event))
        }

        private func location(of event: NSEvent) -> CGPoint {
            convert(event.locationInWindow, from: nil)
        }
    }
}
