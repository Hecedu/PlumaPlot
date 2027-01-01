import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// A window with natural input to type in, which nobody sees.
@MainActor final class MathFieldSession {
    let size: NSSize
    let window: NSWindow
    let defaults: UserDefaults
    /// Always the same, as an empty file stays behind.
    private let name = "PlumaPlotTests.MathField"

    init(
        _ root: some View, size: NSSize = NSSize(width: 1100, height: 700), usesNaturalInput: Bool = true
    ) async throws {
        self.size = size
        defaults = UserDefaults(suiteName: name)!
        defaults.set(usesNaturalInput, forKey: "usesNaturalInput")
        window = NSWindow(size: size)
        window.show(root.defaultAppStorage(defaults))
        // Even if something shows up after all, nobody sees it.
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        try await wait()
    }

    /// With the whole window of the app.
    convenience init(usesNaturalInput: Bool = true) async throws {
        try await self.init(ContentView(), usesNaturalInput: usesNaturalInput)
    }

    func close() {
        window.close()
        defaults.removePersistentDomain(forName: name)
    }

    func wait() async throws { try await updateWindows(for: .milliseconds(400)) }

    /// From top to bottom.
    var fields: [MathFieldView] { window.contentView!.views(of: MathFieldView.self).fromTopToBottom }

    var texts: [String] { fields.map(\.model.text) }
    var active: MathFieldView? { window.firstResponder as? MathFieldView }

    private static let keys: [Character: (code: UInt16, character: Int)] = [
        "←": (123, NSLeftArrowFunctionKey), "→": (124, NSRightArrowFunctionKey),
        "↓": (125, NSDownArrowFunctionKey), "↑": (126, NSUpArrowFunctionKey),
        "⌫": (51, 0x7F), "↩": (36, 0x0D), "⇥": (48, 0x09), "⇤": (48, 0x19),
        "↖": (115, NSHomeFunctionKey),
    ]

    /// Sends the events of a keyboard.
    func press(_ keys: String, modifiers: NSEvent.ModifierFlags = []) async throws {
        for key in keys {
            let special = Self.keys[key]
            let characters = special.map { String(UnicodeScalar($0.character)!) } ?? String(key)
            window.sendEvent(
                try .keyDown(characters, code: special?.code ?? 0, modifiers: modifiers, in: window)
            )
            try await Task.sleep(for: .milliseconds(10))
        }
        try await wait()
    }

    /// Goes through the event queue like the mouse does, as the field takes what follows from there.
    ///
    /// - Parameter view: What the points are measured in. Without one, that is the window.
    func click(
        _ point: NSPoint, in view: NSView? = nil, count: Int = 1, dragTo end: NSPoint? = nil
    ) async throws {
        let events: [(NSEvent.EventType, NSPoint)] = [(.leftMouseDown, point)]
            + (end.map { [(.leftMouseDragged, $0)] } ?? []) + [(.leftMouseUp, end ?? point)]
        for (type, point) in events {
            let location = view?.convert(point, to: nil) ?? point
            NSApp.postEvent(try .mouse(type, at: location, in: window, clickCount: count), atStart: false)
        }
        try await wait()
    }

    /// Measured from the bottom left of the sidebar.
    func clickSidebar(x: Double, y: Double) async throws {
        try await click(NSPoint(x: size.width - 300 + x, y: y))
    }

    func clickMathKey(_ label: String) async throws {
        let position = try MathKey.position(of: label)
        try await clickSidebar(x: position.x, y: position.y)
    }

    /// In the Edit menu. Returns whether there was something to do.
    func choose(_ command: String) async throws -> Bool {
        guard try window.chooseInEditMenu(command) != nil else { return false }
        try await wait()
        return true
    }
}

extension MathKey {
    /// Its middle on the keyboard, measured from the bottom left of the sidebar.
    static func position(of label: String) throws -> CGPoint {
        let row = try #require(rows.firstIndex { $0.contains { $0.label == label } })
        let column = try #require(rows[row].firstIndex { $0.label == label })
        return CGPoint(x: 38 + 56 * Double(column), y: 214 - 36 * Double(row))
    }
}
