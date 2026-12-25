//
//  WindowControls.swift
//  PlumaPlot
//

import SwiftUI

/// Zooms and centers the graph or a fractal.
struct ZoomControls: View {
    /// Called with a zoom factor.
    let onZoom: (Double) -> Void
    /// Called by the middle button.
    let onHome: () -> Void
    var homeHelp = "Center on the origin"
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        HStack(spacing: 0) {
            button("Zoom Out", systemImage: "minus.magnifyingglass", key: "-") {
                onZoom(1 / 1.5)
            }
            .help("Zoom out (⌘−)")
            button("Reset View", systemImage: "scope", key: "0") {
                onHome()
            }
            .help("\(homeHelp) (⌘0)")
            button("Zoom In", systemImage: "plus.magnifyingglass", key: "=") {
                onZoom(1.5)
            }
            .help("Zoom in (⌘=)")
        }
        .buttonStyle(.plain)
        // The glass button style of the other buttons does this by itself.
        .foregroundStyle(appearsActive ? .primary : .tertiary)
        .padding(.horizontal, 4)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func button(
        _ title: String, systemImage: String, key: KeyEquivalent, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            GlassButtonLabel(title: title, systemImage: systemImage)
                .frame(width: 36, height: 32)
                .contentShape(.rect)
        }
        .keyboardShortcut(key)
    }
}

/// Opens and closes the search panel and the sidebar.
struct PanelButtons: View {
    @Binding var isSearchPresented: Bool
    @Binding var isSidebarPresented: Bool

    var body: some View {
        HStack(spacing: 8) {
            Button { isSearchPresented.toggle() } label: {
                GlassButtonLabel(title: "Search", systemImage: "magnifyingglass")
            }
            .keyboardShortcut("f")
            .help(isSearchPresented ? "Close search (⌘F)" : "Find points on a curve (⌘F)")

            SidebarButton(title: "Functions", isSidebarPresented: $isSidebarPresented)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
    }
}

/// Opens and closes the sidebar.
struct SidebarButton: View {
    /// What the sidebar has.
    let title: String
    @Binding var isSidebarPresented: Bool

    var body: some View {
        Button { isSidebarPresented.toggle() } label: {
            GlassButtonLabel(title: title, systemImage: "sidebar.trailing")
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .help(isSidebarPresented ? "Hide \(title.lowercased())" : "Show \(title.lowercased())")
    }
}

/// The symbol of a round glass button.
struct GlassButtonLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .labelStyle(.iconOnly)
            .font(.title3)
            .frame(width: 24, height: 24)
    }
}

#Preview {
    HStack {
        ZoomControls(onZoom: { _ in }, onHome: {})
        PanelButtons(isSearchPresented: .constant(false), isSidebarPresented: .constant(true))
    }
    .padding()
}
