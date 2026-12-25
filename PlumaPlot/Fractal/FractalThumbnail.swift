//
//  FractalThumbnail.swift
//  PlumaPlot
//

import SwiftUI

/// Where the thumbnail can be.
nonisolated enum FractalCorner: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight

    init(nearest point: CGPoint, in size: CGSize) {
        self = switch (point.y < size.height / 2, point.x < size.width / 2) {
        case (true, true): .topLeft
        case (true, false): .topRight
        case (false, true): .bottomLeft
        case (false, false): .bottomRight
        }
    }

    var isTop: Bool { self == .topLeft || self == .topRight }
    var isLeft: Bool { self == .topLeft || self == .bottomLeft }

    var title: String {
        switch self {
        case .topLeft: "Top Left"
        case .topRight: "Top Right"
        case .bottomLeft: "Bottom Left"
        case .bottomRight: "Bottom Right"
        }
    }

    var alignment: Alignment {
        switch self {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        }
    }
}

/// The small set, in a corner of the large one. Drag it to another corner, or drag the point on it if it
/// is the Mandelbrot set. Leaves its buttons in its place while hidden.
struct FractalThumbnail: View {
    @Binding var explorer: FractalExplorer
    /// How far it has been dragged from its corner.
    @State private var dragDistance = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size = CGSize(width: 200, height: 150)
    /// Leaves room for the buttons at the bottom of the window.
    private static let margins = EdgeInsets(top: 12, leading: 12, bottom: 56, trailing: 12)

    /// The middle of the thumbnail while it isn't dragged.
    static func center(in corner: FractalCorner, of container: CGSize) -> CGPoint {
        CGPoint(
            x: corner.isLeft
                ? margins.leading + size.width / 2
                : container.width - margins.trailing - size.width / 2,
            y: corner.isTop
                ? margins.top + size.height / 2
                : container.height - margins.bottom - size.height / 2
        )
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if explorer.isThumbnailHidden {
                    hiddenButtons
                } else {
                    thumbnail(in: geometry.size).offset(dragDistance)
                }
            }
            .transition(.opacity)
            .padding(Self.margins)
            .frame(
                width: geometry.size.width, height: geometry.size.height,
                alignment: explorer.thumbnailCorner.alignment
            )
        }
    }

    private var name: String { explorer.isJuliaLarge ? "Mandelbrot Set" : "Julia Set" }

    /// The one to show it again is right in the corner.
    private var hiddenButtons: some View {
        HStack(spacing: 8) {
            if !explorer.thumbnailCorner.isLeft { exploreButton }
            button("Show \(name)", systemImage: "pip", help: "Show the small picture") {
                setHidden(false)
            }
            if explorer.thumbnailCorner.isLeft { exploreButton }
        }
    }

    private var exploreButton: some View {
        button(
            "Explore \(name)", systemImage: "rectangle.2.swap",
            help: explorer.isJuliaLarge
                ? "Swap to explore the Mandelbrot set"
                : "Swap to explore this Julia set"
        ) {
            explorer.swap()
        }
    }

    private func thumbnail(in container: CGSize) -> some View {
        let size = Self.size
        let set = explorer.smallSet, viewport = set.home(in: size)
        return FractalPicture(
            set: set, viewport: viewport, steps: explorer.steps(for: viewport),
            palette: explorer.palette, point: explorer.c
        )
        .id(explorer.isJuliaLarge)
        .frame(width: size.width, height: size.height)
        // Also keeps clicks from the large picture.
        .overlay {
            GraphInput(
                onPan: {
                    dragDistance.width += $0.width
                    dragDistance.height += $0.height
                },
                onZoom: { _, _ in },
                onPanEnd: { drop(in: container) },
                isOnCurve: { explorer.isOnPoint($0, in: size, isSmall: true) },
                onTraceStart: { explorer.grabPoint(at: $0, in: size, isSmall: true) },
                onTrace: { explorer.movePoint(to: $0, in: size, isSmall: true) },
                cursor: .arrow, curveCursor: .openHand, traceCursor: .closedHand
            )
        }
        .overlay(alignment: .topTrailing) {
            button("Hide \(name)", systemImage: "xmark", help: "Hide the small picture") {
                setHidden(true)
            }
            .padding(6)
        }
        .overlay(alignment: .bottomTrailing) {
            exploreButton.padding(6)
        }
        .clipShape(.rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.35), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
        .contextMenu {
            Picker("Position", selection: Binding { explorer.thumbnailCorner } set: { move(to: $0) }) {
                ForEach(FractalCorner.allCases, id: \.self) { Text($0.title) }
            }
            .pickerStyle(.inline)
            Button("Hide") { setHidden(true) }
        }
    }

    private func button(
        _ title: String, systemImage: String, help: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { GlassButtonLabel(title: title, systemImage: systemImage) }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .help(help)
    }

    // MARK: Moving and hiding

    private var animation: Animation? { reduceMotion ? nil : .snappy }

    /// Goes to the nearest corner from where it was dragged.
    private func drop(in container: CGSize) {
        let center = Self.center(in: explorer.thumbnailCorner, of: container)
        move(to: FractalCorner(
            nearest: CGPoint(x: center.x + dragDistance.width, y: center.y + dragDistance.height),
            in: container
        ))
    }

    private func move(to corner: FractalCorner) {
        withAnimation(animation) {
            explorer.thumbnailCorner = corner
            dragDistance = .zero
        }
    }

    private func setHidden(_ isHidden: Bool) {
        withAnimation(animation) { explorer.isThumbnailHidden = isHidden }
    }
}
