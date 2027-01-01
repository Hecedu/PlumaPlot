import AppKit
import Testing
import UniformTypeIdentifiers
@testable import PlumaPlot

/// Windows with files, as the system opens and saves them.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct GraphDocumentTests {
    /// The system may still answer them later.
    private static var closers: [NSObject] = []

    private func wait() async throws { try await updateWindows(for: .milliseconds(500)) }

    private let controller = NSDocumentController.shared

    init() {
        // Documents aren't saved on their own while a test looks at them.
        controller.autosavingDelay = 0
    }

    private func window(of document: NSDocument) throws -> NSWindow {
        try #require(document.windowControllers.first?.window)
    }

    /// In the first row, which has the focus in a new window.
    private func type(_ text: String, in window: NSWindow) async throws {
        window.makeKeyAndOrderFront(nil)
        try await wait()
        let field = try #require(window.firstResponder as? any NSTextInputClient)
        field.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        try await wait()
    }

    private func scroll(_ window: NSWindow) async throws {
        try #require(window.graphInputs.first).scroll(x: 30, y: 40)
        try await wait()
    }

    private final class Closer: NSObject {
        var closes = false

        @objc func document(_ document: NSDocument, shouldClose: Bool, contextInfo: UnsafeMutableRawPointer?) {
            closes = shouldClose
        }
    }

    /// Doesn't close it.
    private func closesWithoutAsking(_ document: NSDocument) async throws -> Bool {
        let closer = Closer()
        Self.closers.append(closer)
        document.canClose(
            withDelegate: closer, shouldClose: #selector(Closer.document(_:shouldClose:contextInfo:)),
            contextInfo: nil
        )
        try await wait()
        return closer.closes
    }

    /// Instead of a panel to choose a file.
    @Test func appStartsWithAnEmptyGraph() throws {
        #expect(controller.documentClass(forType: "B-Llage.PlumaPlot.graph") != nil)
        #expect(!UserDefaults.standard.bool(forKey: "NSShowAppCentricOpenPanelInsteadOfUntitledFile"))
        #expect(!NSApp.windows.contains { $0 is NSOpenPanel })
    }

    @Test func newWindowHasNothingToSave() async throws {
        let document = try await NSDocument.openNew()
        defer { document.closeWithoutSaving() }
        let window = try window(of: document)
        #expect(window.alphaValue == 0 || !HiddenWindows.areWanted)
        #expect(!document.isDocumentEdited && !document.hasUnautosavedChanges)
    }

    @Test func typingIsAChange() async throws {
        let document = try await NSDocument.openNew()
        defer { document.closeWithoutSaving() }
        try await type("x^2", in: window(of: document))
        #expect(document.isDocumentEdited && document.hasUnautosavedChanges)
    }

    /// Nobody is asked about it, but it is saved along with other changes.
    @Test(.enabled(if: HiddenWindows.areWanted)) func lookingAroundCanBeDiscarded() async throws {
        let document = try await NSDocument.openNew()
        defer { document.closeWithoutSaving() }
        let window = try window(of: document)
        try await scroll(window)
        let count = HiddenWindows.preventedPanelCount
        #expect(try await closesWithoutAsking(document) && HiddenWindows.preventedPanelCount == count)
        // Typing after that is a change nevertheless.
        try await type("x", in: window)
        #expect(try await !closesWithoutAsking(document))
        #expect(HiddenWindows.preventedPanelCount > count)
    }

    @Test func savedFileOpensAgain() async throws {
        let url = URL.temporary("plumaplot")
        defer { try? FileManager.default.removeItem(at: url) }
        let document = try await NSDocument.openNew()
        try await type("x + 3", in: window(of: document))
        try await scroll(window(of: document))
        try await document.save(to: url)
        #expect(!document.isDocumentEdited && document.fileURL?.lastPathComponent == url.lastPathComponent)
        let content = try WindowFile.content(from: Data(contentsOf: url))
        #expect(content.graphRows.map(\.typing.text) == ["x + 3"])
        #expect(content.graphViewport.center != GraphViewport().center)
        document.closeWithoutSaving()
        try await wait()

        let (opened, _) = try await controller.openDocument(withContentsOf: url, display: true)
        defer { opened.closeWithoutSaving() }
        try await wait()
        let window = try window(of: opened)
        // Opening it doesn't change it.
        #expect(!opened.isDocumentEdited && !opened.hasUnautosavedChanges)
        try await opened.save(to: url)
        #expect(try WindowFile.content(from: Data(contentsOf: url)) == content)
        // In a file, the view is something to save.
        try await scroll(window)
        #expect(opened.hasUnautosavedChanges)
        try await opened.autosave(withImplicitCancellability: false)
        #expect(!opened.hasUnautosavedChanges)
        let moved = try WindowFile.content(from: Data(contentsOf: url))
        #expect(moved.graphViewport != content.graphViewport && moved.graphRows == content.graphRows)
    }

    /// The window of a file has the undo manager of the file.
    @Test func changesCanBeUndone() async throws {
        let url = URL.temporary("plumaplot")
        defer { try? FileManager.default.removeItem(at: url) }
        let document = try await NSDocument.openNew()
        defer { document.closeWithoutSaving() }
        let window = try window(of: document)
        func texts() async throws -> [String] {
            try await document.save(to: url)
            return try WindowFile.content(from: Data(contentsOf: url)).graphRows.map(\.typing.text)
        }
        try await type("x + 3", in: window)
        // Leaving the row makes a step of it.
        window.makeFirstResponder(nil)
        try await wait()
        #expect(try await texts() == ["x + 3"])
        #expect(window.undoManager === document.undoManager && window.undoManager?.canUndo == true)
        let undo = Selector(("undo:")), redo = Selector(("redo:"))
        #expect(window.firstResponder?.tryToPerform(undo, with: nil) == true)
        try await wait()
        #expect(document.isDocumentEdited)
        #expect(try await texts() == [""])
        #expect(window.firstResponder?.tryToPerform(redo, with: nil) == true)
        try await wait()
        #expect(try await texts() == ["x + 3"])
    }

    // MARK: Tabs

    /// The highest control in the sidebar, measured from the top of the window.
    private func topOfSidebar(in window: NSWindow) throws -> Double {
        func controls(_ view: NSView) -> [NSView] {
            let isControl = view is any MathKeyTarget || view is NSControl
            return isControl ? [view] : view.subviews.flatMap(controls)
        }
        let content = try #require(window.contentView)
        let tops = controls(content).map { $0.convert($0.bounds, to: nil) }
            .filter { $0.minX > window.frame.width - 300 && $0.height > 0 }
            .map { window.frame.height - $0.maxY }
        return try #require(tops.min())
    }

    private func openTabs(_ count: Int, mode: AppMode = .graph) async throws -> [NSDocument] {
        var content = WindowContent()
        content.mode = mode
        let url = URL.temporary("plumaplot")
        defer { try? FileManager.default.removeItem(at: url) }
        try WindowFile.data(for: content).write(to: url)
        var documents = [try await controller.openDocument(withContentsOf: url, display: true).0]
        try await wait()
        let first = try window(of: documents[0])
        while documents.count < count {
            documents.append(try await .openNew())
            let tab = try window(of: documents.last!)
            if first.tabGroup == nil || tab.tabGroup !== first.tabGroup {
                first.addTabbedWindow(tab, ordered: .above)
            }
        }
        first.makeKeyAndOrderFront(nil)
        try await wait()
        return documents
    }

    private func follow(_ document: NSDocument) throws -> WindowTabs {
        let tabs = WindowTabs()
        tabs.follow(try window(of: document))
        return tabs
    }

    /// The sidebar has all of the height, as if there were no tabs, which are only above the graph.
    @Test(arguments: AppMode.allCases) func sidebarKeepsItsHeight(mode: AppMode) async throws {
        let single = try await openTabs(1, mode: mode)
        let top = try topOfSidebar(in: window(of: single[0]))
        single.forEach { $0.closeWithoutSaving() }
        try await wait()

        let documents = try await openTabs(2, mode: mode)
        defer { documents.forEach { $0.closeWithoutSaving() } }
        let window = try window(of: documents[0])
        #expect(window.tabGroup?.isTabBarVisible == true)
        // Right below the strip at the top, without space for another bar.
        #expect((32..<48).contains(top))
        #expect(try topOfSidebar(in: window) == top)
        // Also after switching there and back.
        for document in documents.reversed() {
            let tab = try self.window(of: document)
            tab.makeKeyAndOrderFront(nil)
            try await wait()
            #expect(tab.titlebarAccessoryViewControllers.allSatisfy { $0.isHidden })
            #expect(tab.frame.height - tab.contentLayoutRect.maxY <= 32)
        }
        #expect(try topOfSidebar(in: window) == top)
    }

    @Test func tabsAreSelectedMovedAndClosed() async throws {
        var documents = try await openTabs(3)
        defer { documents.forEach { $0.closeWithoutSaving() } }
        let windows = try documents.map(window), tabs = try follow(documents[0])
        let group = try #require(windows[0].tabGroup), old = group.windows
        #expect(tabs.isBarShown && tabs.tabs.map(\.id) == old.map { ObjectIdentifier($0) })
        #expect(tabs.selectedID == ObjectIdentifier(windows[0]))

        tabs.select(ObjectIdentifier(old[2]))
        try await wait()
        #expect(group.selectedWindow === old[2] && tabs.selectedID == ObjectIdentifier(old[2]))

        // The selected one, and one that isn't.
        tabs.move(ObjectIdentifier(old[2]), to: 0)
        #expect(group.windows == [old[2], old[0], old[1]] && group.selectedWindow === old[2])
        tabs.move(ObjectIdentifier(old[0]), to: 2)
        #expect(group.windows == [old[2], old[1], old[0]] && group.selectedWindow === old[2])
        try await wait()
        #expect(tabs.tabs.map(\.id) == group.windows.map { ObjectIdentifier($0) })

        tabs.close(ObjectIdentifier(old[1]))
        try await wait()
        #expect(tabs.tabs.count == 2 && group.windows == [old[2], old[0]])
        documents.removeAll { document in !controller.documents.contains(document) }
        #expect(documents.count == 2)
    }

    @Test func newTabComesLast() async throws {
        var documents = try await openTabs(2)
        defer { documents.forEach { $0.closeWithoutSaving() } }
        let tabs = try follow(documents[0]), group = try #require(window(of: documents[0]).tabGroup)
        let old = group.windows, count = controller.documents.count
        tabs.add()
        try await wait()
        #expect(controller.documents.count == count + 1)
        documents.append(try #require(controller.documents.first { document in
            document.windowControllers.first?.window.map { !old.contains($0) && group.windows.contains($0) } == true
        }))
        let new = try window(of: documents.last!)
        #expect(group.windows == old + [new] && group.selectedWindow === new && tabs.tabs.count == 3)
        #expect(new.titlebarAccessoryViewControllers.allSatisfy { $0.isHidden })
    }

    @Test func draggedTabsGoToTheNearestPlace() {
        func target(_ index: Int, _ distance: Double) -> Int {
            WindowTabBar.target(from: index, distance: distance, width: 100, count: 4)
        }
        #expect(target(1, 40) == 1 && target(1, 60) == 2 && target(1, -60) == 0)
        #expect(target(1, 900) == 3 && target(1, -900) == 0)
    }

    /// Reverting makes the window start over with what is in the file.
    @Test func earlierVersionComesBack() async throws {
        let url = URL.temporary("plumaplot")
        defer { try? FileManager.default.removeItem(at: url) }
        let document = try await NSDocument.openNew()
        defer { document.closeWithoutSaving() }
        try await type("x + 3", in: window(of: document))
        try await document.save(to: url)
        try await type("4", in: window(of: document))
        #expect(document.isDocumentEdited)
        try document.revert(toContentsOf: url, ofType: UTType.plumaPlot.identifier)
        try await wait()
        #expect(!document.isDocumentEdited)
        // The window has the old text again, as that is what gets saved.
        try await scroll(window(of: document))
        try await document.save(to: url)
        #expect(try WindowFile.content(from: Data(contentsOf: url)).graphRows.map(\.typing.text) == ["x + 3"])
    }

    private func press(
        _ key: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], in window: NSWindow
    ) async throws {
        try window.press(key, code: code, modifiers: modifiers)
        try await wait()
    }

    /// Whether what a mode shows is where it was at first.
    private func isHome(_ content: WindowContent, in mode: AppMode) -> Bool {
        switch mode {
        case .graph: content.graphViewport == GraphViewport()
        case .space: content.spaceViewport == SpaceViewport()
        case .fractal: content.fractal.visits.allSatisfy { $0.mandelbrotView == nil }
        }
    }

    /// F in the menu bar does the same, but the menu bar is off while the windows are hidden.
    @Test(arguments: AppMode.allCases) func resetButtonCentersTheView(mode: AppMode) async throws {
        let document = try await openTabs(1, mode: mode)[0]
        defer { document.closeWithoutSaving() }
        let window = try window(of: document)
        try await scroll(window)
        #expect(try await !isHome(document.savedContent(), in: mode))
        try await press("0", code: 29, modifiers: .command, in: window)
        #expect(try await isHome(document.savedContent(), in: mode))
    }

    /// Takes the place of F in the menu bar, which is off while the windows are hidden.
    private final class KeyCounter: NSObject {
        var count = 0

        @objc func press() { count += 1 }
    }

    /// A field that is hidden along with its mode would go on taking keys.
    @Test func plainKeysReachTheMenuInOtherModes() async throws {
        let counter = KeyCounter()
        let item = NSMenuItem(title: "Test", action: #selector(KeyCounter.press), keyEquivalent: "j")
        item.keyEquivalentModifierMask = []
        item.target = counter
        let menu = try #require(NSApp.mainMenu?.items.last?.submenu)
        menu.addItem(item)
        defer { menu.removeItem(item) }

        let document = try await NSDocument.openNew()
        defer { document.closeWithoutSaving() }
        let window = try window(of: document)
        try await type("x", in: window)
        // The switch between the modes.
        for (index, x) in [130.0, 76, 40].enumerated() {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(try .mouse(type, at: NSPoint(x: x, y: window.frame.height - 60), in: window))
                try await updateWindows(for: .milliseconds(50))
            }
            try await wait()
            // The first row of a new 3D graph is there to type in right away, until the graph is clicked.
            if index == 1 { window.makeFirstResponder(nil) }
            try await press("j", code: 38, in: window)
            let content = try await document.savedContent()
            #expect(content.mode == [.fractal, .space, .graph][index])
            #expect(content.graphRows.first?.typing.text == "x")
            #expect(counter.count == index + 1)
        }
    }

    @Test func fIsStillALetterInAField() async throws {
        let document = try await NSDocument.openNew()
        defer { document.closeWithoutSaving() }
        let window = try window(of: document)
        try await scroll(window)
        try await type("x + ", in: window)
        try await press("f", code: 3, in: window)
        let content = try await document.savedContent()
        #expect(content.graphRows.first?.typing.text == "x + f")
        #expect(!isHome(content, in: .graph))
    }

    @Test func exportIsInTheFileMenu() throws {
        let items = try #require(NSApp.mainMenu).updatedItems()
        let export = try #require(items.first { $0.title == "Export…" })
        #expect(export.keyEquivalent.lowercased() == "e")
        #expect(export.keyEquivalentModifierMask == [.command, .shift] || export.keyEquivalent == "E")
        #expect(items.contains { $0.title.hasPrefix("Save") } && items.contains { $0.title.hasPrefix("Open") })
    }
}
