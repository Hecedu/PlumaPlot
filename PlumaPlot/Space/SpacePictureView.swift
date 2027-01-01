//
//  SpacePictureView.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// Draws a picture of space whenever it changes.
struct SpacePictureView: NSViewRepresentable {
    let picture: SpacePicture
    let pipelines: SpacePipelines

    func makeNSView(context: Context) -> MetalView { MetalView(pipelines: pipelines) }

    func updateNSView(_ view: MetalView, context: Context) {
        view.metalLayer.picture = picture
        view.needsDisplay = true
    }

    final class MetalView: NSView, CALayerDelegate {
        let metalLayer: PictureLayer
        /// Waiting for a place to draw would block the interface while nobody can see it.
        lazy var isSeen: () -> Bool = { [unowned self] in
            window?.occlusionState.contains(.visible) == true
        }

        init(pipelines: SpacePipelines) {
            metalLayer = PictureLayer(renderer: SpaceRenderer(pipelines: pipelines))
            super.init(frame: .zero)
            wantsLayer = true
            layerContentsRedrawPolicy = .duringViewResize
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func makeBackingLayer() -> CALayer { metalLayer }
        /// Clicks are for the view on top of it.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        /// AppKit doesn't call `updateLayer` for a layer that isn't its own.
        func display(_ layer: CALayer) {
            guard isSeen() else { return }
            metalLayer.drawPicture()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default, name = NSWindow.didChangeOcclusionStateNotification
            center.removeObserver(self, name: name, object: nil)
            guard let window else { return }
            center.addObserver(self, selector: #selector(drawAgain), name: name, object: window)
            needsDisplay = true
        }

        @objc private func drawAgain() { needsDisplay = true }
    }

    final class PictureLayer: CAMetalLayer {
        private let renderer: SpaceRenderer?
        var picture: SpacePicture?

        init(renderer: SpaceRenderer) {
            self.renderer = renderer
            super.init()
            device = renderer.pipelines.device
            pixelFormat = SpacePipelines.pixelFormat
            colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            isOpaque = true
            // Shows it together with the numbers, which are drawn by SwiftUI.
            presentsWithTransaction = true
        }

        /// Core Animation makes copies for animations, which never draw.
        override init(layer: Any) {
            renderer = nil
            super.init(layer: layer)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// Returns whether there was something to draw, and a place for it.
        @discardableResult func drawPicture() -> Bool {
            guard let renderer, let picture else { return false }
            let size = picture.size.pixels(at: picture.displayScale)
            guard size.width > 0, size.height > 0 else { return false }
            contentsScale = picture.displayScale
            if drawableSize != size { drawableSize = size }
            guard let drawable = nextDrawable(), let commands = renderer.pipelines.queue.makeCommandBuffer()
            else { return false }
            renderer.draw(picture, to: drawable.texture, with: commands)
            commands.commit()
            commands.waitUntilScheduled()
            drawable.present()
            return true
        }

        /// For pictures of the window, which can't have what is only on the graphics chip.
        override func render(in context: CGContext) {
            guard let picture, let image = renderer?.image(of: picture) else { return }
            context.draw(image, in: bounds)
        }
    }
}
