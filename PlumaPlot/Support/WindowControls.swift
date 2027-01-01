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
    /// Whether the menu bar is about something else, such as the window behind a sheet.
    var hasOwnShortcuts = false
    /// How much a step zooms, also from the menu bar.
    static let step = 1.5

    var body: some View {
        GlassButtonGroup {
            GlassGroupButton(command: .zoomOut, systemImage: "minus.magnifyingglass", help: "Zoom out") {
                onZoom(1 / Self.step)
            }
            GlassGroupButton(command: .resetView, systemImage: "scope", help: homeHelp, action: onHome)
            GlassGroupButton(command: .zoomIn, systemImage: "plus.magnifyingglass", help: "Zoom in") {
                onZoom(Self.step)
            }
        }
        .environment(\.hasOwnShortcuts, hasOwnShortcuts)
    }
}

private extension EnvironmentValues {
    @Entry var hasOwnShortcuts = false
}

/// Turns a fractal to the next quarter turn, where the menu bar can't be used.
struct RotateControls: View {
    let onRotate: (FractalTurn) -> Void

    var body: some View {
        GlassButtonGroup {
            ForEach(FractalTurn.allCases, id: \.self) { turn in
                GlassGroupButton(command: turn.command, systemImage: turn.systemImage, help: turn.title) {
                    onRotate(turn)
                }
            }
        }
        .environment(\.hasOwnShortcuts, true)
    }
}

/// Buttons that belong together, in one capsule.
struct GlassButtonGroup<Content: View>: View {
    var paddedEdges = Edge.Set.horizontal
    var padding = 4.0
    @ViewBuilder let content: Content
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        HStack(spacing: 0) { content }
            .buttonStyle(.plain)
            // The glass button style of the other buttons does this by itself.
            .foregroundStyle(appearsActive ? .primary : .tertiary)
            .padding(paddedEdges, padding)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

private struct GlassGroupButton: View {
    let command: AppCommand
    let systemImage: String
    let help: String
    let action: () -> Void
    @Environment(\.hasOwnShortcuts) private var hasOwnShortcuts

    var body: some View {
        Button(action: action) {
            GlassButtonLabel(title: command.title, systemImage: systemImage)
                .frame(width: 36, height: 32)
                .contentShape(.rect)
        }
        .secondShortcut(for: command)
        .background { if hasOwnShortcuts { firstShortcut } }
        .help(help, for: command)
    }

    /// A button can only have one.
    private var firstShortcut: some View {
        Button(command.title, action: action)
            .shortcut(for: command)
            .opacity(0)
            .allowsHitTesting(false)
            .focusable(false)
            .accessibilityHidden(true)
    }
}

/// Shows and hides the grid of the graph or on a fractal. Filled while it is shown.
struct GridButton: View {
    @Binding var isGridShown: Bool

    var body: some View {
        GlassToggle(
            title: "Grid", systemImage: "grid",
            help: isGridShown ? "Hide the grid" : "Show a grid with coordinates", command: .toggleGrid,
            isOn: $isGridShown
        )
    }
}

/// Chooses whether dragging a surface of the 3D graph traces it. Filled while it does.
struct TraceButton: View {
    @Binding var tracesSurfaces: Bool

    var body: some View {
        GlassToggle(
            title: "Trace Surfaces", systemImage: "hand.point.up.left",
            help: tracesSurfaces
                ? "Drag surfaces to turn the graph again" : "Drag surfaces to trace them (or hold ⌥)",
            isOn: $tracesSurfaces
        )
    }
}

/// A round button that is filled while it is on.
struct GlassToggle: View {
    let title: String
    let systemImage: String
    let help: String
    /// Does the same from the menu bar.
    var command: AppCommand?
    @Binding var isOn: Bool
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Button { isOn.toggle() } label: {
            GlassButtonLabel(title: title, systemImage: systemImage)
                // As high as the zoom buttons.
                .frame(width: 32, height: 32)
                .background(isOn ? Color.accentColor : .clear, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(appearsActive ? .primary : .tertiary))
        .glassEffect(.regular.interactive(), in: .circle)
        .help(help, for: command)
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// Opens and closes the search panel and the sidebar.
struct PanelButtons: View {
    @Binding var isSearchPresented: Bool
    @Binding var isSidebarPresented: Bool

    var body: some View {
        HStack(spacing: 8) {
            GlassButton(
                title: "Search", systemImage: "magnifyingglass",
                help: isSearchPresented ? "Close search" : "Find points on a curve", command: .search
            ) { isSearchPresented.toggle() }

            SidebarButton(title: "Functions", isSidebarPresented: $isSidebarPresented)
        }
    }
}

/// Opens and closes the sidebar.
struct SidebarButton: View {
    /// What the sidebar has.
    let title: String
    @Binding var isSidebarPresented: Bool

    var body: some View {
        GlassButton(
            title: title, systemImage: "sidebar.trailing",
            help: "\(isSidebarPresented ? "Hide" : "Show") \(title.lowercased())", command: .toggleSidebar
        ) { isSidebarPresented.toggle() }
    }
}

/// A round button with a symbol.
struct GlassButton: View {
    let title: String
    let systemImage: String
    let help: String
    /// Does the same from the menu bar.
    var command: AppCommand?
    let action: () -> Void

    var body: some View {
        Button(action: action) { GlassButtonLabel(title: title, systemImage: systemImage) }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .help(help, for: command)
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

/// The border of the space above it, which is as high as a title bar and moves the window in place of one. Goes
/// on top of a sidebar, whose content ends there. In full screen, there is no such space, and no border.
struct TitleBarBorder: View {
    var body: some View {
        GeometryReader { geometry in
            let height = geometry.safeAreaInsets.top
            if height > 0 {
                Divider()
                WindowDragArea()
                    .frame(height: height)
                    .offset(y: -height)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: 1)
    }
}

private struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}
}

#Preview {
    HStack {
        ZoomControls(onZoom: { _ in }, onHome: {})
        PanelButtons(isSearchPresented: .constant(false), isSidebarPresented: .constant(true))
    }
    .padding()
}
