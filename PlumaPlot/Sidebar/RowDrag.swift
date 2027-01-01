//
//  RowDrag.swift
//  PlumaPlot
//

import SwiftUI

/// A row of the sidebar on its way to another place. Heights are measured from the top of the first row, also
/// those that are scrolled out of view.
nonisolated struct RowDrag: Equatable {
    let id: PlottedFunction.ID
    /// Where the pointer took hold of the row, from its top.
    let grabOffset: Double
    /// The pointer, from the top of the visible part of the list. It can stay there while the list scrolls.
    var pointer: Double

    /// Where a row is in the list.
    struct Span: Equatable {
        let top: Double
        let bottom: Double

        var middle: Double { (top + bottom) / 2 }
    }

    /// A place between two rows, or at an end.
    struct Gap: Equatable {
        /// The row below it. Missing at the end.
        let nextID: PlottedFunction.ID?
        let height: Double
    }

    /// Where the row would go. Missing next to its own place, where it would stay.
    func gap(in ids: [PlottedFunction.ID], spans: [PlottedFunction.ID: Span], scrolled: Double) -> Gap? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        let pointer = pointer + scrolled
        let target = ids.firstIndex { spans[$0].map { pointer < $0.middle } ?? false } ?? ids.count
        guard target != index, target != index + 1 else { return nil }
        if target < ids.count {
            return spans[ids[target]].map { Gap(nextID: ids[target], height: $0.top) }
        }
        return ids.last.flatMap { spans[$0] }.map { Gap(nextID: nil, height: $0.bottom) }
    }

    /// How far the row is from its place. It follows the pointer, but not out of the list.
    func offset(in ids: [PlottedFunction.ID], spans: [PlottedFunction.ID: Span], scrolled: Double) -> Double {
        guard let span = spans[id], let first = ids.first.flatMap({ spans[$0] }),
              let last = ids.last.flatMap({ spans[$0] }) else { return 0 }
        return (pointer + scrolled - grabOffset - span.top)
            .clamped(to: first.top - span.top...max(first.top - span.top, last.bottom - span.bottom))
    }

    /// Points per second to scroll by, if the pointer is close to an edge of the list or beyond it. Faster
    /// further out.
    func scrollSpeed(height: Double) -> Double {
        let margin = min(36, height / 4)
        guard margin > 0 else { return 0 }
        let depth = pointer < margin ? pointer - margin : max(0, pointer - (height - margin))
        return (depth / margin).clamped(to: -2...2) * 350
    }
}

/// How far the list is scrolled, and how far it can be. At 0, the first row is at the top of the visible part.
nonisolated struct RowScroll: Equatable {
    var offset = 0.0
    /// Of the visible part.
    var height = 0.0
    var range = 0.0...0.0

    init() {}

    init(_ geometry: ScrollGeometry) {
        offset = geometry.contentOffset.y + geometry.contentInsets.top
        // Without the insets.
        height = geometry.containerSize.height
        range = 0...max(0, geometry.contentSize.height - height)
    }
}

/// Shows where a dragged row will go.
struct RowInsertionLine: View {
    var body: some View {
        Capsule()
            .fill(.tint)
            .frame(height: 3)
            .overlay(alignment: .leading) {
                Circle()
                    .strokeBorder(.tint, lineWidth: 2)
                    .background(Color(nsColor: .windowBackgroundColor), in: .circle)
                    .frame(width: 9, height: 9)
            }
            // Next to the colors, where it could get lost.
            .padding(.leading, RowHandle.width + 3)
            .padding(.trailing, 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
