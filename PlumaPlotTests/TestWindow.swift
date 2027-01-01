import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

extension NSWindow {
    convenience init(size: CGSize, styleMask: StyleMask = [.titled]) {
        self.init(
            contentRect: CGRect(origin: .zero, size: size), styleMask: styleMask, backing: .buffered,
            defer: false
        )
        // Swift releases it once nothing uses it.
        isReleasedWhenClosed = false
    }

    /// Opens it with this view. It takes a moment until everything is in place.
    func show(_ view: some View, isKey: Bool = true) {
        let size = contentRect(forFrameRect: frame).size
        contentViewController = NSHostingController(rootView: view.withDefaultSettings())
        // The controller changed it.
        setContentSize(size)
        if isKey { makeKeyAndOrderFront(nil) } else { orderFront(nil) }
    }

    /// Those to type in, from top to bottom, also while they show a formula.
    var textFields: [NSTextField] {
        contentView?.views(of: NSTextField.self).filter(\.isEditable).fromTopToBottom ?? []
    }

    /// From top to bottom.
    var segmentedControls: [NSSegmentedControl] {
        contentView?.views(of: NSSegmentedControl.self).fromTopToBottom ?? []
    }

    var graphInputs: [GraphInput.InputView] { contentView?.views(of: GraphInput.InputView.self) ?? [] }

    /// The app looks for Command keys first, and for others only once nothing in the window takes them.
    func press(_ key: String, code: UInt16, modifiers: NSEvent.ModifierFlags = []) throws {
        let event = try NSEvent.keyDown(key, code: code, modifiers: modifiers, in: self)
        if !modifiers.contains(.command) || !performKeyEquivalent(with: event) { sendEvent(event) }
    }

    /// Asks the active text field first and then what it is in. Returns the title that the command had, such
    /// as “Undo Typing”, or nil if there was nothing to do.
    func chooseInEditMenu(_ command: String) throws -> String? {
        let item = NSMenuItem(title: "", action: Selector(command + ":"), keyEquivalent: "")
        var responder = firstResponder
        while let current = responder, !current.responds(to: item.action) {
            responder = current.nextResponder
        }
        let target = try #require(responder)
        guard (target as? NSMenuItemValidation)?.validateMenuItem(item) == true else { return nil }
        target.perform(item.action, with: nil)
        return item.title
    }
}

extension NSView {
    /// Itself and everything in it, from back to front.
    func views<Found: NSView>(of type: Found.Type) -> [Found] {
        [self as? Found].compactMap(\.self) + subviews.flatMap { $0.views(of: type) }
    }

    /// Whether any of it is in the part that its window shows.
    var isInView: Bool {
        guard let content = window?.contentView else { return false }
        return !isHiddenOrHasHiddenAncestor && content.bounds.intersects(convert(bounds, to: content))
    }

    /// - Parameter name: Keeps the picture in the results of the tests, to look at it.
    @discardableResult func picture(named name: String? = nil) throws -> NSBitmapImageRep {
        layoutSubtreeIfNeeded()
        // Two pixels per point on any screen. The Macs that test on GitHub only have one.
        let colorSpace = try #require(bitmapImageRepForCachingDisplay(in: bounds)).colorSpace
        let picture = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        )?.retagging(with: colorSpace))
        picture.size = bounds.size
        cacheDisplay(in: bounds, to: picture)
        if let name {
            let png = try #require(picture.representation(using: .png, properties: [:]))
            Attachment.record(png, named: "\(name).png")
        }
        return picture
    }
}

extension Array where Element: NSView {
    var fromTopToBottom: [Element] {
        sorted { $0.convert($0.bounds, to: nil).minY > $1.convert($1.bounds, to: nil).minY }
    }
}

extension NSMenu {
    /// Each is followed by those of its submenu.
    func updatedItems() -> [NSMenuItem] {
        update()
        return items.flatMap { [$0] + ($0.submenu?.updatedItems() ?? []) }
    }
}

extension NSColorPanel {
    /// Like a click on a color in it.
    func choose(_ color: NSColor) {
        self.color = color
        NSApp.sendAction(#selector(ColorPanel.change), to: ColorPanel.shared, from: self)
    }
}
