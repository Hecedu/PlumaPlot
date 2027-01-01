//
//  WindowTabBar.swift
//  PlumaPlot
//

import SwiftUI

/// The tabs of the window, above the graph only. Looks and works like the system's, which can't be kept clear
/// of the sidebar. Drag a tab to move it.
struct WindowTabBar: View {
    let tabs: WindowTabs

    static let height = 28.0
    /// Below that, they scroll.
    private static let minimumTabWidth = 90.0

    @State private var drag: (id: WindowTabs.Tab.ID, distance: Double)?
    @GestureState private var isDragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        HStack(spacing: 6) {
            GeometryReader { geometry in
                let width = max(
                    Self.minimumTabWidth, geometry.size.width / Double(max(1, tabs.tabs.count))
                )
                ScrollViewReader { scroller in
                    ScrollView(.horizontal) {
                        HStack(spacing: 0) {
                            ForEach(Array(tabs.tabs.enumerated()), id: \.element.id) { index, tab in
                                item(tab, at: index, width: width)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: tabs.selectedID, initial: true) { _, id in
                        if let id { scroller.scrollTo(id) }
                    }
                }
            }
            .clipShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .accessibilityGroup("Tabs")

            Button(action: tabs.add) {
                Label("New Tab", systemImage: "plus")
                    .labelStyle(.iconOnly)
                    .frame(width: Self.height, height: Self.height)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .help("Open a new graph in a tab")
        }
        .foregroundStyle(appearsActive ? .primary : .tertiary)
        // Also when the drag is canceled, which doesn't end it.
        .onChange(of: isDragging) { if !isDragging { drag = nil } }
        .frame(height: Self.height)
        .padding(.horizontal, 8)
    }

    private func item(_ tab: WindowTabs.Tab, at index: Int, width: Double) -> some View {
        WindowTabItem(tab: tab, isSelected: tab.id == tabs.selectedID, tabs: tabs)
            .frame(width: width, height: Self.height)
            .offset(x: offset(of: tab.id, at: index, width: width))
            .zIndex(drag?.id == tab.id ? 1 : 0)
            .animation(
                reduceMotion || drag?.id == tab.id ? nil : .snappy(duration: 0.2), value: target(width: width)
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 5, coordinateSpace: .global)
                    .updating($isDragging) { _, isDragging, _ in isDragging = true }
                    .onChanged { drag = (tab.id, $0.translation.width) }
                    .onEnded { _ in
                        let target = target(width: width)
                        drag = nil
                        if let target { tabs.move(tab.id, to: target) }
                    }
            )
    }

    /// Where the dragged tab would go.
    private func target(width: Double) -> Int? {
        guard let drag, let index = tabs.tabs.firstIndex(where: { $0.id == drag.id }) else { return nil }
        return Self.target(from: index, distance: drag.distance, width: width, count: tabs.tabs.count)
    }

    static func target(from index: Int, distance: Double, width: Double, count: Int) -> Int {
        guard width > 0, count > 0 else { return index }
        return (index + Int((distance / width).rounded())).clamped(to: 0...count - 1)
    }

    /// Follows the pointer, and the others make room.
    private func offset(of id: WindowTabs.Tab.ID, at index: Int, width: Double) -> Double {
        guard let drag, let target = target(width: width),
              let start = tabs.tabs.firstIndex(where: { $0.id == drag.id }) else { return 0 }
        if id == drag.id {
            return drag.distance.clamped(
                to: -Double(start) * width...Double(tabs.tabs.count - 1 - start) * width
            )
        }
        if start < index, index <= target { return -width }
        if target <= index, index < start { return width }
        return 0
    }
}

private struct WindowTabItem: View {
    let tab: WindowTabs.Tab
    let isSelected: Bool
    let tabs: WindowTabs
    @State private var isHovered = false

    var body: some View {
        Button { tabs.select(tab.id) } label: {
            Text(tab.title)
                .font(.callout)
                .fontWeight(isSelected ? .medium : .regular)
                .lineLimit(1)
                // They all end in the same extension.
                .truncationMode(.tail)
                // Stays in the middle whether or not there is a button.
                .padding(.horizontal, 26)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    .primary.opacity(isSelected ? 0.15 : isHovered ? 0.06 : 0), in: .capsule.inset(by: 2)
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Close Tab") { tabs.close(tab.id) }
        .overlay(alignment: .leading) {
            if isHovered {
                Button { tabs.close(tab.id) } label: {
                    Label("Close Tab", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .font(.caption.weight(.semibold))
                        .frame(width: 18, height: 18)
                        .background(.primary.opacity(0.12), in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .help("Close this tab")
                .padding(.leading, 5)
                // It has an action for that.
                .accessibilityHidden(true)
            }
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Close Tab") { tabs.close(tab.id) }
            if tabs.tabs.count > 1 {
                Button("Close Other Tabs") { tabs.closeOthers(than: tab.id) }
            }
            Divider()
            if tabs.tabs.count > 1 {
                Button("Move Tab to New Window") { tabs.moveToNewWindow(tab.id) }
            }
            Button("Show All Tabs") { tabs.showAll() }
        }
    }
}
