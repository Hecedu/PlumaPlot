import AppKit
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized) struct ModeMenuTests {
    /// What the item may say while there is no window.
    private func titles(of command: AppCommand) -> [String] {
        switch command {
        case .search: ["Show Search", "Hide Search"]
        case .findValue: ["Value"]
        case .findMaximum: ["Maximum"]
        case .findMinimum: ["Minimum"]
        case .findIntercept: ["Y Intercept", "Z Intercept"]
        case .findIntersection: ["Intersection"]
        case .toggleGrid: ["Show Grid", "Hide Grid"]
        case .toggleKeyboard: ["Show Math Keyboard", "Hide Math Keyboard"]
        case .toggleSidebar: ["Show Sidebar", "Hide Sidebar"]
        case .toggleVisibility: ["Show on Graph", "Hide on Graph"]
        case .toggleSmallPicture: ["Show Small Picture", "Hide Small Picture"]
        case .swapSets: ["Explore Julia Set", "Explore Mandelbrot Set"]
        default: [command.title]
        }
    }

    private func item(for command: AppCommand) -> NSMenuItem? {
        let menu = NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.title == command.menu.title }
        return menu?.updatedItems().first { titles(of: command).contains($0.title) }
    }

    private func shortcut(of command: AppCommand) -> KeyShortcut? {
        item(for: command).flatMap { KeyShortcut($0) }
    }

    @Test func menusAreInOrder() throws {
        let menu = try #require(NSApp.mainMenu)
        let titles = menu.items.dropFirst().map { $0.submenu?.title ?? $0.title }
        #expect(titles == ["File", "Edit", "View", "Function", "3D", "Fractal", "Window", "Help"])
        #expect(menu.updatedItems().contains { $0.title.hasPrefix("Settings") && $0.keyEquivalent == "," })
    }

    @Test(arguments: AppCommand.allCases) func commandIsInItsMenuWithItsShortcut(command: AppCommand) throws {
        // Only with the first key does AppKit take away those that it needs itself.
        let event = try NSEvent.keyDown("\u{F70E}", code: 111, modifiers: [.command, .option, .control])
        #expect(NSApp.mainMenu?.performKeyEquivalent(with: event) == false)
        let item = try #require(item(for: command), "\(command)")
        #expect(KeyShortcut(item) == ShortcutStore.shared.shortcut(for: command))
    }

    /// Without Command, so that fields still take the letter.
    @Test func resetViewIsF() throws {
        let item = try #require(item(for: .resetView))
        #expect(item.keyEquivalent == "f" && item.keyEquivalentModifierMask == [])
    }

    @Test func noShortcutIsUsedTwice() throws {
        let items = try #require(NSApp.mainMenu).updatedItems()
        let shortcuts = items.filter { !$0.isAlternate }.compactMap { KeyShortcut($0) }
        let used = Dictionary(grouping: shortcuts) { $0 }.filter { $1.count > 1 }.keys.map(\.symbols)
        #expect(used.isEmpty)
        // Those that aren't in the menu bar don't take one from it either.
        for command in AppCommand.allCases {
            if let second = command.secondShortcut { #expect(!shortcuts.contains(second)) }
        }
    }

    /// Changes in the Settings window apply right away.
    @Test func changedShortcutIsInTheMenu() async throws {
        let store = ShortcutStore.shared
        defer { store.restoreAll() }
        let new = KeyShortcut("y", [.option, .command])
        store.set(new, for: .rotateLeft)
        store.set(nil, for: .rotateRight)
        store.set(KeyShortcut("p", [.control, .command]), for: .addTable)
        try await waitUntil { shortcut(of: .rotateLeft) == new }
        #expect(shortcut(of: .rotateLeft) == new)
        try await waitUntil { shortcut(of: .rotateRight) == nil }
        #expect(item(for: .rotateRight)?.keyEquivalent == "")
        #expect(shortcut(of: .addTable) == KeyShortcut("p", [.control, .command]))
        store.restoreAll()
        try await waitUntil { shortcut(of: .rotateLeft) == KeyShortcut("l", .command) }
        #expect(shortcut(of: .rotateLeft) == KeyShortcut("l", .command))
    }

    @Test func separatorsAreBetweenItems() throws {
        for menu in try #require(NSApp.mainMenu).items.compactMap(\.submenu) {
            let items = menu.items.filter { !$0.isHidden && !$0.isAlternate }
            #expect(!zip(items, items.dropFirst()).contains { $0.isSeparatorItem && $1.isSeparatorItem }, "\(menu.title)")
        }
    }
}
