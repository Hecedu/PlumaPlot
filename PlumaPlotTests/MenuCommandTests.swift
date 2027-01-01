import AppKit
import Testing
@testable import PlumaPlot

/// Presses the shortcuts in a window, as the menu bar gets them.
@MainActor @Suite(.serialized, .takesTurnsWithWindows, .enabled(if: HiddenWindows.areWanted))
final class MenuCommandTests {
    private let document: NSDocument
    private let window: NSWindow

    init() async throws {
        document = try await .openNew()
        window = try #require(document.windowControllers.first?.window)
        window.makeKeyAndOrderFront(nil)
        try await updateWindows(for: .milliseconds(500))
    }

    isolated deinit { document.closeWithoutSaving() }

    private func content() async throws -> WindowContent { try await document.savedContent() }

    /// The key that has it on the keyboard of whoever runs this.
    private func event(for shortcut: KeyShortcut) throws -> NSEvent {
        var flags: CGEventFlags = []
        if shortcut.modifiers.contains(.command) { flags.insert(.maskCommand) }
        if shortcut.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if shortcut.modifiers.contains(.control) { flags.insert(.maskControl) }
        for shift in shortcut.modifiers.contains(.shift) ? [true] : [false, true] {
            for code in 0..<128 {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)
                event?.flags = shift ? flags.union(.maskShift) : flags
                if let event = event.flatMap(NSEvent.init(cgEvent:)), event.type == .keyDown,
                   KeyShortcut(event) == shortcut { return event }
            }
        }
        throw CocoaError(.featureUnsupported)
    }

    /// The window gets them first. Returns whether anything took it.
    @discardableResult private func press(_ shortcut: KeyShortcut?) async throws -> Bool {
        let event = try event(for: #require(shortcut))
        let isTaken = window.performKeyEquivalent(with: event)
            || NSApp.mainMenu?.performKeyEquivalent(with: event) == true
        try await updateWindows(for: .milliseconds(700))
        return isTaken
    }

    @discardableResult private func press(_ command: AppCommand) async throws -> Bool {
        try await press(ShortcutStore.shared.shortcut(for: command))
    }

    @Test func graphIsChanged() async throws {
        let scale = try await content().graphViewport.scale
        try await press(.zoomIn)
        #expect(try await content().graphViewport.scale == scale * ZoomControls.step)
        try await press(AppCommand.zoomIn.secondShortcut)
        #expect(try await content().graphViewport.scale == scale * ZoomControls.step * ZoomControls.step)
        try await press(.zoomOut)
        try await press(AppCommand.resetView.secondShortcut)
        #expect(try await content().graphViewport.scale == scale)
        for isShown in [false, true] {
            try await press(.toggleGrid)
            #expect(try await content().isGraphGridShown == isShown)
        }
    }

    @Test func rowsAreAddedWhileTheSidebarIsHidden() async throws {
        #expect(try await !press(.moveUp))
        try await press(.toggleSidebar)
        #expect(try await !press(.removeRow))
        try await press(.addEquation)
        #expect(try await content().graphRows.count == 2)
        // It is there again, with the focus in the new row.
        #expect(window.firstResponder is any NSTextInputClient)
        try await press(.toggleVisibility)
        #expect(try await content().graphRows.map(\.isVisible) == [true, false])
        try await press(.moveUp)
        #expect(try await content().graphRows.map(\.isVisible) == [false, true])
        try await press(.removeRow)
        #expect(try await content().graphRows.map(\.isVisible) == [true])
    }

    @Test func fractalIsExploredAndSaved() async throws {
        #expect(try await !press(.swapSets))
        try await press(.showFractal)
        #expect(try await content().mode == .fractal)
        #expect(try await !press(.addEquation))
        for isJulia in [true, false] {
            try await press(.swapSets)
            #expect(try await content().fractal.isJuliaLarge == isJulia)
        }
        try await press(.rotateLeft)
        try await updateWindows(for: .milliseconds(700))
        let angle = try #require(await content().fractal.visits.first?.mandelbrotView?.angle)
        #expect(abs(abs(angle) - .pi / 2) < 1e-9)

        try await press(.toggleSidebar)
        try await press(.zoomIn)
        let library = FractalLibrary.shared, old = library.places.count
        try await press(.savePlace)
        try await updateWindows(for: .milliseconds(700))
        #expect(library.places.count == old + 1)
        // To name it.
        #expect(NSApp.windows.contains { $0.isVisible && $0.className.contains("Popover") })
        #expect(try await !press(.savePlace))
        #expect(library.places.count == old + 1)
        window.undoManager?.undo()
        #expect(library.places.count == old)
    }

    /// Its gallery only then starts to look for places, and is there anew once it has them.
    @Test func placeInAJuliaSetIsNamed() async throws {
        for command in [AppCommand.showFractal, .swapSets, .rotateLeft] { try await press(command) }
        try await updateWindows(for: .milliseconds(700))
        let library = FractalLibrary.shared, old = library.places.count
        try await press(.savePlace)
        try await updateWindows(for: .seconds(3))
        #expect(library.places.count == old + 1)
        #expect(NSApp.windows.contains { $0.isVisible && $0.className.contains("Popover") })
        window.undoManager?.undo()
        #expect(library.places.count == old)
    }

    @Test func helpOpens() async throws {
        func helpWindow() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.title == ShortcutsHelp.title } }
        #expect(helpWindow() == nil)
        try await press(.showShortcuts)
        #expect(helpWindow() != nil)
        helpWindow()?.close()
    }

    @Test func spaceGraphIsTurned() async throws {
        try await press(.showSpace)
        // Named as in the search panel there.
        let find = try #require(NSApp.mainMenu?.items.first { $0.submenu?.title == "Edit" }?.submenu)
        find.delegate?.menuNeedsUpdate?(find)
        let titles = find.items.first { $0.title == "Find" }?.submenu?.items.map(\.title) ?? []
        #expect(titles.contains("Z Intercept") && !titles.contains("Y Intercept"))
        let old = try await content().spaceViewport
        try await press(.turnLeft)
        #expect(try await content().spaceViewport.direction != old.direction)
    }

    /// The menus don't have to open in between.
    @Test func newShortcutTurnsOnAndOff() async throws {
        let store = ShortcutStore.shared, new = KeyShortcut("y", [.option, .command])
        defer { store.restoreAll() }
        try await press(.showSpace)
        #expect(try await !press(new))
        store.set(new, for: .toggleOrthographic)
        try await updateWindows(for: .milliseconds(200))
        for isOn in [true, false, true] {
            try await press(new)
            #expect(try await content().spaceViewport.isOrthographic == isOn)
        }
        store.restoreAll()
        try await updateWindows(for: .milliseconds(200))
        #expect(try await !press(new))
    }

    @Test func newWindowsStartWithTheSettings() async throws {
        document.closeWithoutSaving()
        let defaults = UserDefaults.app
        defaults.set(AppMode.space.rawValue, forKey: AppSettings.startMode.key)
        defer { defaults.removeObject(forKey: AppSettings.startMode.key) }
        let new = try await Self()
        #expect(try await new.content().mode == .space)
        #expect(!new.document.isDocumentEdited)
    }
}
