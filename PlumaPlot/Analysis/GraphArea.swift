//
//  GraphArea.swift
//  PlumaPlot
//

import SwiftUI

/// Where the graph or a fractal is drawn. The sidebar covers its right side.
///
/// Viewports are for the part in view, so what is in its middle stays there while the sidebar slides or the
/// window is resized. The part shares its top left corner with the whole picture. Points on screen are the
/// same in both, and `GraphViewport.widened` converts the viewport.
nonisolated struct GraphArea: Equatable {
    /// With the covered part.
    var size = CGSize.zero
    var coveredWidth = 0.0

    var visibleSize: CGSize {
        CGSize(width: max(0, size.width - coveredWidth), height: size.height)
    }

    var visibleFrame: CGRect { CGRect(origin: .zero, size: visibleSize) }
}

nonisolated extension GraphArea {
    /// Where the picture goes on behind the window's buttons and the sidebar.
    static let extendedEdges: Edge.Set = [.top, .trailing]

    /// From the part that is clear of them.
    init(extending geometry: GeometryProxy) {
        let size = geometry.size, insets = geometry.safeAreaInsets
        self.init(
            size: CGSize(width: size.width + insets.trailing, height: size.height + insets.top),
            coveredWidth: insets.trailing
        )
    }
}

extension View {
    /// Goes on behind the window's buttons and the sidebar. Everything on top of it stays clear of them.
    func extendedGraph(onAreaChange: @escaping (GraphArea) -> Void) -> some View {
        ignoresSafeArea(edges: GraphArea.extendedEdges)
            .onGeometryChange(for: GraphArea.self, of: GraphArea.init(extending:), action: onAreaChange)
    }
}
