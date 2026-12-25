//
//  PopUpMenuButton.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// A button that opens a menu next to it. SwiftUI's own `Menu` loses the glass of its button style.
struct PopUpMenuButton<Label: View>: View {
    let items: [PopUpMenuItem]
    @ViewBuilder let label: Label
    @State private var anchor = MenuAnchor()

    var body: some View {
        Button {
            // After the click, which would otherwise last until the menu closes.
            RunLoop.main.perform(inModes: [.common]) { [anchor, items] in
                MainActor.assumeIsolated { anchor.open(items) }
            }
        } label: {
            label
        }
        .background { MenuAnchorView(anchor: anchor) }
        .accessibilityHint("Opens a menu")
    }
}

/// A choice in the menu of a `PopUpMenuButton`.
struct PopUpMenuItem {
    let title: String
    let systemImage: String
    let action: () -> Void
}

/// Where the menu goes.
private final class MenuAnchor {
    weak var view: NSView?

    func open(_ items: [PopUpMenuItem]) {
        guard let view, let window = view.window else { return }
        let menu = NSMenu()
        menu.items = items.map { MenuItem($0) }

        // Below the button, or above it if there is no space.
        let gap = 6.0
        let button = window.convertToScreen(view.convert(view.bounds, to: nil))
        let bottom = window.screen?.visibleFrame.minY ?? 0
        let fitsBelow = button.minY - gap - menu.size.height >= bottom
        let top = fitsBelow ? -gap : view.bounds.height + gap + menu.size.height
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: top), in: view)
    }
}

private struct MenuAnchorView: NSViewRepresentable {
    let anchor: MenuAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

private final class MenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ item: PopUpMenuItem) {
        handler = item.action
        super.init(title: item.title, action: #selector(choose), keyEquivalent: "")
        target = self
        image = NSImage(systemSymbolName: item.systemImage, accessibilityDescription: nil)
        // The system hides icons in menus otherwise.
        if #available(macOS 27, *) { preferredImageVisibility = .visible }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func choose() {
        handler()
    }
}
