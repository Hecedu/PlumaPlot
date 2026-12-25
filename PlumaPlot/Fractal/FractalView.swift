//
//  FractalView.swift
//  PlumaPlot
//

import SwiftUI

/// The Mandelbrot set and the Julia set for one of its points, one large and one small. Drag to pan,
/// scroll or pinch to zoom, and drag the point or click the Mandelbrot set to move it. Double-click
/// and hold to zoom in, or out with Option.
struct FractalView: View {
    @Binding var explorer: FractalExplorer
    /// Called with the size of the large picture.
    var onSizeChange: (CGSize) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let viewport = explorer.viewport(in: size)
            FractalPicture(
                set: explorer.largeSet, viewport: viewport, steps: explorer.steps(for: viewport),
                palette: explorer.palette, point: explorer.c, isExplorable: true,
                jumpCount: explorer.jumpCount
            )
            // Starts without the picture of the other set.
            .id(explorer.isJuliaLarge)
            .overlay {
                GraphInput(
                    onPan: { translation in move(in: size) { $0.pan(by: translation) } },
                    onZoom: { factor, location in
                        move(in: size) { $0.zoom(by: factor, around: location, in: size) }
                    },
                    onZoomStep: { factor, location in
                        explorer.zoom(by: factor, around: location, in: size, glides: !reduceMotion)
                    },
                    isOnCurve: { explorer.isOnPoint($0, in: size) },
                    onTraceStart: { explorer.grabPoint(at: $0, in: size) },
                    onTrace: { explorer.movePoint(to: $0, in: size) },
                    onClick: { explorer.placePoint(at: $0, in: size) },
                    cursor: explorer.isJuliaLarge ? .openHand : .crosshair,
                    curveCursor: .openHand, traceCursor: .closedHand,
                    zoomsWhileHolding: true,
                    onHoldZoomStart: { explorer.undoPlacing() }
                )
            }
            .background {
                if explorer.isGliding {
                    FrameClock { explorer.advanceGlide(by: $0, in: size) }
                }
            }
        }
        .onGeometryChange(for: CGSize.self, of: \.size, action: onSizeChange)
        // Behind the window's buttons. Everything on top of the picture stays clear of them.
        .ignoresSafeArea(edges: .top)
        .overlay { FractalThumbnail(explorer: $explorer) }
    }

    private func move(in size: CGSize, _ change: (inout GraphViewport) -> Void) {
        var viewport = explorer.viewport(in: size)
        change(&viewport)
        explorer.setViewport(viewport, in: size)
    }
}

/// Reports each frame, with the seconds since the last one.
private struct FrameClock: View {
    let onFrame: (Double) -> Void

    var body: some View {
        TimelineView(.animation) { timeline in
            Color.clear.onChange(of: timeline.date) { last, date in
                // Without a jump after the app was busy.
                onFrame(min(date.timeIntervalSince(last), 0.1))
            }
        }
    }
}

/// A set at any size. While a new picture is calculated, the last ones are moved and scaled.
struct FractalPicture: View {
    let set: FractalSet
    let viewport: GraphViewport
    let steps: Int
    let palette: FractalPalette
    /// Marked, if this is the Mandelbrot set.
    let point: Complex?
    /// Changes when the view goes somewhere else at once, to fade there.
    let jumpCount: Int
    @State private var painter: FractalPainter
    /// How visible the picture is on top of the old one.
    @State private var fade = 1.0
    @Environment(\.displayScale) private var displayScale

    /// - Parameter isExplorable: Whether it gets moved and zoomed.
    init(
        set: FractalSet, viewport: GraphViewport, steps: Int, palette: FractalPalette,
        point: Complex? = nil, isExplorable: Bool = false, jumpCount: Int = 0
    ) {
        self.set = set
        self.viewport = viewport
        self.steps = steps
        self.palette = palette
        self.point = point
        self.jumpCount = jumpCount
        _painter = State(initialValue: FractalPainter(isExplorable: isExplorable))
    }

    private struct Update: Equatable {
        let request: FractalRequest
        let jumpCount: Int
    }

    var body: some View {
        GeometryReader { geometry in
            let update = Update(
                request: FractalRequest(
                    set: set, viewport: viewport, size: geometry.size, displayScale: displayScale,
                    steps: steps, palette: palette
                ),
                jumpCount: jumpCount
            )
            ZStack {
                if let old = painter.old { canvas(old.layers, at: old.viewport) }
                canvas(painter.layers, at: viewport).opacity(painter.old == nil ? 1 : fade)
            }
            .onAppear { painter.paint(update.request) }
            .onChange(of: update) { last, update in
                let isJump = last.jumpCount != update.jumpCount && last.request != update.request
                if isJump { fade = 0 }
                painter.paint(update.request, leaving: isJump ? last.request.viewport : nil)
            }
            .onChange(of: painter.isReadyToFade) { _, isReady in
                guard isReady, let old = painter.old else { return }
                withAnimation(.easeInOut(duration: 0.2)) { fade = 1 } completion: {
                    painter.dropOld(old.id)
                }
            }
            .onDisappear { painter.stop() }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(set == .mandelbrot ? "Mandelbrot set" : "Julia set")
    }

    private func canvas(_ layers: FractalLayers, at viewport: GraphViewport) -> some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for layer in layers.visible(at: viewport) {
                context.draw(
                    Image(decorative: layer.image, scale: 1), in: layer.frame(on: viewport, in: size)
                )
            }
            if set == .mandelbrot, let point { mark(point, at: viewport, in: context, size: size) }
        }
    }

    private func mark(
        _ point: Complex, at viewport: GraphViewport, in context: GraphicsContext, size: CGSize
    ) {
        let center = viewport.screenPoint(x: point.re, y: point.im, in: size)
        guard center.x.isFinite, center.y.isFinite else { return }
        let ring = Path(ellipseIn: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10))
        // Visible on any color.
        context.stroke(ring, with: .color(.black.opacity(0.7)), lineWidth: 4)
        context.stroke(ring, with: .color(.white), lineWidth: 2)
    }
}

#Preview {
    @Previewable @State var explorer = FractalExplorer()
    FractalView(explorer: $explorer)
        .frame(width: 800, height: 600)
}
