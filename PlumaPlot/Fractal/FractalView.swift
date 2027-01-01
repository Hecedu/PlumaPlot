//
//  FractalView.swift
//  PlumaPlot
//

import SwiftUI

/// The Mandelbrot set, or that of another formula, and the Julia set for one of its points, one large
/// and one small. Drag to pan, scroll or pinch to zoom, twist with two fingers to turn, and drag the point to
/// move it, or Command-click where it should go. Double-click and hold to zoom in, or out with Option.
struct FractalView: View {
    @Binding var explorer: FractalExplorer
    /// Called with where the large picture is, and how much of it the sidebar covers.
    var onAreaChange: (GraphArea) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let area = GraphArea(extending: geometry)
            // The explorer's viewport is for the part in view. Points on screen are the same in all of it.
            let size = area.visibleSize
            let viewport = explorer.viewport(in: size).widened(by: area.coveredWidth)
            FractalPicture(
                set: explorer.largeSet, viewport: viewport, steps: explorer.steps(for: viewport),
                palette: explorer.palette, name: explorer.formula.nameInSentences,
                point: explorer.c, isExplorable: true,
                jumpCount: explorer.jumpCount
            )
            // Starts without the picture of the other set.
            .id(explorer.isJuliaLarge)
            .accessibilityValue(FractalTurn.description(of: viewport.angle))
            .accessibilityActions {
                ForEach(FractalTurn.allCases, id: \.self) { turn in
                    Button(turn.title) { explorer.rotate(turn, in: area, glides: !reduceMotion) }
                }
            }
            .overlay {
                if explorer.isGridShown {
                    let topInset = geometry.safeAreaInsets.top
                    PlaneGrid(
                        viewport: viewport, variableName: explorer.largeSet.variableName,
                        coveredWidth: area.coveredWidth,
                        // Below the switch between the modes.
                        topInset: topInset + 12 + ModeSwitch.height,
                        bottomInset: FractalThumbnail.margins.bottom,
                        coveredFrame: FractalThumbnail.frame(
                            in: explorer.thumbnailCorner, of: geometry.size,
                            isHidden: explorer.isThumbnailHidden
                        ).offsetBy(dx: 0, dy: topInset)
                    )
                }
            }
            .overlay {
                GraphInput(
                    onPan: { translation in move(in: size) { $0.pan(by: translation) } },
                    onZoom: { factor, location in
                        move(in: size) { $0.zoom(by: factor, around: location, in: size) }
                    },
                    onZoomStep: { factor, location in
                        explorer.zoom(by: factor, around: location, in: size, glides: !reduceMotion)
                    },
                    onRotate: { angle, location in
                        if explorer.twist(by: angle, around: location, in: size) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                        }
                    },
                    onRotateEnd: { explorer.endTwist(around: $0, in: size, glides: !reduceMotion) },
                    isOnCurve: { explorer.isOnPoint($0, in: size) },
                    onTraceStart: { explorer.grabPoint(at: $0, in: size) },
                    onPlace: { explorer.placePoint(at: $0, in: size) },
                    onTrace: { explorer.movePoint(to: $0, in: size) },
                    // The hand is for the point, as on the small picture.
                    cursor: explorer.isJuliaLarge ? .openHand : .arrow,
                    curveCursor: .openHand, traceCursor: .closedHand,
                    zoomsWhileHolding: true
                )
                // The pointer would change over the sidebar.
                .padding(.trailing, area.coveredWidth)
            }
            .background {
                if explorer.isGliding {
                    FrameClock { explorer.advanceGlide(by: $0, in: size) }
                }
            }
            // Behind the window's buttons and the sidebar. Everything on top of the picture stays clear
            // of them.
            .ignoresSafeArea(edges: GraphArea.extendedEdges)
        }
        .onGeometryChange(for: GraphArea.self, of: GraphArea.init(extending:), action: onAreaChange)
        .overlay { FractalThumbnail(explorer: $explorer) }
    }

    private func move(in size: CGSize, _ change: (inout GraphViewport) -> Void) {
        var viewport = explorer.viewport(in: size)
        change(&viewport)
        explorer.setViewport(viewport, in: size)
    }
}

/// A set at any size. While a new picture is calculated, the last ones are moved and scaled.
struct FractalPicture: View {
    let set: FractalSet
    let viewport: GraphViewport
    let steps: Int
    let palette: FractalPalette
    /// What to call the set, if this is the set of all c.
    let name: String
    /// Marked, if this is the set of all c.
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
        name: String = "", point: Complex? = nil, isExplorable: Bool = false, jumpCount: Int = 0
    ) {
        self.set = set
        self.viewport = viewport
        self.steps = steps
        self.palette = palette
        self.name = name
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
        .accessibilityLabel(set.c == nil ? name : "Julia set")
    }

    private func canvas(_ layers: FractalLayers, at viewport: GraphViewport) -> some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for layer in layers.visible(at: viewport) {
                let image = Image(decorative: layer.image, scale: 1)
                let frame = layer.frame(on: viewport, in: size), turn = layer.turn(on: viewport)
                guard turn != 0 else {
                    context.draw(image, in: frame)
                    continue
                }
                var turned = context
                turned.translateBy(x: frame.minX, y: frame.minY)
                turned.rotate(by: .radians(turn))
                turned.draw(image, in: CGRect(origin: .zero, size: frame.size))
            }
            if set.c == nil, let point { mark(point, at: viewport, in: context, size: size) }
        }
    }

    private func mark(
        _ point: Complex, at viewport: GraphViewport, in context: GraphicsContext, size: CGSize
    ) {
        let center = viewport.screenPoint(x: point.re, y: point.im, in: size)
        guard center.isFinite else { return }
        let ring = Path(ellipseIn: CGRect(center: center, radius: 5))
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
