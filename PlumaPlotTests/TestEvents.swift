import AppKit
import Testing
@testable import PlumaPlot

extension NSEvent {
    /// - Parameter location: From the bottom left of the window.
    static func mouse(
        _ type: EventType, at location: CGPoint, in window: NSWindow? = nil, clickCount: Int = 1,
        modifiers: ModifierFlags = []
    ) throws -> NSEvent {
        try #require(mouseEvent(
            with: type, location: location, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window?.windowNumber ?? 0,
            context: nil, eventNumber: 0, clickCount: clickCount, pressure: 1
        ))
    }

    static func keyDown(
        _ characters: String, code: UInt16, modifiers: ModifierFlags = [], in window: NSWindow? = nil
    ) throws -> NSEvent {
        try #require(keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window?.windowNumber ?? 0,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
            keyCode: code
        ))
    }
}

extension GraphInput.InputView {
    func scroll(x: Int32 = 0, y: Int32, units: CGScrollEventUnit = .pixel) throws {
        let event = try #require(CGEvent(
            scrollWheelEvent2Source: nil, units: units, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0
        ))
        scrollWheel(with: try #require(NSEvent(cgEvent: event)))
    }
}
