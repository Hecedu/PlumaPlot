//
//  FractalThumbnail.swift
//  PlumaPlot
//

import SwiftUI

/// Where the thumbnail can be. The names of the cases are in files, so they stay.
nonisolated enum FractalCorner: String, CaseIterable {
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
        Alignment(horizontal: isLeft ? .leading : .trailing, vertical: isTop ? .top : .bottom)
    }
}

/// The small set, in a corner of the large one. Drag it to another corner, or drag the point on it if it
/// is the Mandelbrot set or another set of all c. Leaves its buttons in its place while hidden.
struct FractalThumbnail: View {
    @Binding var explorer: FractalExplorer
    /// How far it has been dragged from its corner.
    @State private var dragDistance = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let size = CGSize(width: 200, height: 150)
    /// Leaves room for the buttons at the bottom of the window.
    static let margins = EdgeInsets(top: 12, leading: 12, bottom: 56, trailing: 12)

    /// The switch between the modes is only at the top left.
    private static func topMargin(in corner: FractalCorner) -> Double {
        corner == .topLeft ? margins.top + ModeSwitch.height + 12 : margins.top
    }

    /// With room for the two buttons that are left while it is hidden.
    private static let hiddenSize = CGSize(width: 90, height: 40)

    /// Where the thumbnail is while it isn't dragged, or its buttons while it is hidden.
    static func frame(
        in corner: FractalCorner, of container: CGSize, isHidden: Bool = false
    ) -> CGRect {
        let size = isHidden ? hiddenSize : size
        return CGRect(
            x: corner.isLeft ? margins.leading : container.width - margins.trailing - size.width,
            y: corner.isTop ? topMargin(in: corner) : container.height - margins.bottom - size.height,
            width: size.width, height: size.height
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
            .padding(.top, Self.topMargin(in: explorer.thumbnailCorner) - Self.margins.top)
            .frame(
                width: geometry.size.width, height: geometry.size.height,
                alignment: explorer.thumbnailCorner.alignment
            )
        }
    }

    private var name: String { explorer.smallSetName }

    /// The one to show it again is right in the corner.
    private var hiddenButtons: some View {
        HStack(spacing: 8) {
            if !explorer.thumbnailCorner.isLeft { exploreButton }
            GlassButton(title: "Show \(name)", systemImage: "pip", help: "Show the small picture") {
                setHidden(false)
            }
            if explorer.thumbnailCorner.isLeft { exploreButton }
        }
    }

    private var exploreButton: some View {
        GlassButton(
            title: "Explore \(name)", systemImage: "rectangle.2.swap",
            help: explorer.isJuliaLarge
                ? "Swap to explore the \(explorer.formula.nameInSentences)"
                : "Swap to explore this Julia set",
            command: .swapSets
        ) { explorer.swap() }
    }

    private func thumbnail(in container: CGSize) -> some View {
        let size = Self.size
        let set = explorer.smallSet, viewport = set.home(in: size)
        return FractalPicture(
            set: set, viewport: viewport, steps: explorer.steps(for: viewport),
            palette: explorer.palette, name: explorer.formula.nameInSentences, point: explorer.c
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
                onPanEnd: { drop(in: container) },
                isOnCurve: { explorer.isOnPoint($0, in: size, isSmall: true) },
                onTraceStart: { explorer.grabPoint(at: $0, in: size, isSmall: true) },
                onPlace: { explorer.placePoint(at: $0, in: size, isSmall: true) },
                onTrace: { explorer.movePoint(to: $0, in: size, isSmall: true) },
                cursor: .arrow, curveCursor: .openHand, traceCursor: .closedHand
            )
        }
        .overlay(alignment: .topTrailing) {
            GlassButton(title: "Hide \(name)", systemImage: "xmark", help: "Hide the small picture") {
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

    // MARK: Moving and hiding

    private var animation: Animation? { reduceMotion ? nil : .snappy }

    /// Goes to the nearest corner from where it was dragged.
    private func drop(in container: CGSize) {
        let dragged = Self.frame(in: explorer.thumbnailCorner, of: container)
            .offsetBy(dx: dragDistance.width, dy: dragDistance.height)
        move(to: FractalCorner(nearest: dragged.center, in: container))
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
