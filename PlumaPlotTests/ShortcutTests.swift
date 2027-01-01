import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

struct KeyShortcutTests {
    @Test(arguments: [
        (KeyShortcut("E", [.command, .shift]), "⇧⌘E", "shift command e", "Shift Command E"),
        (KeyShortcut("f"), "F", "f", "F"),
        (KeyShortcut("-", .command), "⌘−", "command -", "Command Minus"),
        (KeyShortcut(KeyShortcut.upArrow, [.command, .control]), "⌃⌘↑", "control command uparrow",
         "Control Command Up Arrow"),
        (KeyShortcut(KeyShortcut.delete, [.command, .shift, .option, .control]), "⌃⌥⇧⌘⌫",
         "control option shift command delete", "Control Option Shift Command Delete"),
        (KeyShortcut("\u{F708}"), "F5", "f5", "F5"),
        (KeyShortcut(" ", .command), "⌘Space", "command space", "Command Space"),
    ])
    func textIsReadable(shortcut: KeyShortcut, symbols: String, saved: String, spoken: String) {
        #expect(shortcut.symbols == symbols && shortcut.spokenText == spoken)
        #expect(shortcut.savedText == saved && KeyShortcut(savedText: saved) == shortcut)
    }

    @Test(arguments: ["", "command", "hyper a", "command ab", "a command"])
    func otherTextIsNone(text: String) { #expect(KeyShortcut(savedText: text) == nil) }

    @Test func keysAreNamedAsInMenus() {
        #expect(KeyShortcut(plain: "e", shifted: "E", modifiers: [.shift, .command]) == KeyShortcut("e", [.shift, .command]))
        // The upper character stands for Shift, except for digits.
        #expect(KeyShortcut(plain: "/", shifted: "?", modifiers: [.shift, .command]) == KeyShortcut("?", .command))
        #expect(KeyShortcut(plain: "/", shifted: "?", modifiers: .command) == KeyShortcut("/", .command))
        #expect(KeyShortcut(plain: "1", shifted: "!", modifiers: [.shift, .command]) == KeyShortcut("1", [.shift, .command]))
        #expect(KeyShortcut(plain: "\u{7F}", shifted: "\u{7F}", modifiers: .shift) == KeyShortcut(KeyShortcut.delete, .shift))
        #expect(KeyShortcut(plain: "\u{F739}", shifted: nil, modifiers: []) == nil)
    }

    /// As a keyboard sends them, but only to this test.
    @Test(arguments: [
        (123, KeyShortcut.leftArrow), (126, KeyShortcut.upArrow), (51, KeyShortcut.delete), (36, "\r"), (48, "\t"),
        (49, " "), (53, KeyShortcut.escape), (96, "\u{F708}"), (115, "\u{F729}"), (117, "\u{F728}"),
    ] as [(CGKeyCode, Character)])
    func pressedKeysAreKnown(code: CGKeyCode, key: Character) throws {
        for (flags, modifiers) in [
            ([], []), (.maskCommand, .command), ([.maskShift, .maskAlternate], [.shift, .option]),
        ] as [(CGEventFlags, KeyShortcut.Modifiers)] {
            let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true))
            event.flags = flags
            #expect(KeyShortcut(try #require(NSEvent(cgEvent: event))) == KeyShortcut(key, modifiers))
        }
    }

    @Test func keysForTypingAreKept() {
        let arrow = KeyShortcut.leftArrow, delete = KeyShortcut.delete
        for shortcut in [
            KeyShortcut(arrow), KeyShortcut(arrow, .option), KeyShortcut(arrow, .command),
            KeyShortcut(arrow, [.shift, .command]), KeyShortcut(delete), KeyShortcut(delete, .command),
            KeyShortcut(delete, .option), KeyShortcut("\r"), KeyShortcut("\t", .control), KeyShortcut(" ", .shift),
        ] { #expect(shortcut.isForTyping, "\(shortcut.symbols)") }
        for shortcut in [
            KeyShortcut(arrow, [.option, .command]), KeyShortcut(arrow, [.control, .command]),
            KeyShortcut(delete, [.shift, .command]), KeyShortcut("\r", .command), KeyShortcut("f"),
            KeyShortcut("\u{F708}"),
        ] { #expect(!shortcut.isForTyping, "\(shortcut.symbols)") }
    }
}

@MainActor struct ShortcutStoreTests {
    private let defaults = TemporaryDefaults()

    @Test func usualOnesAreAllDifferentAndPossible() {
        let shortcuts = AppCommand.allCases.flatMap { [$0.standardShortcut, $0.secondShortcut] }.compactMap(\.self)
        #expect(Set(shortcuts).count == shortcuts.count)
        #expect(shortcuts.allSatisfy { !$0.isForTyping && !KeyShortcut.helpMenu.contains($0) })
        #expect(AppCommand.Menu.allCases.flatMap(\.commands).count == AppCommand.allCases.count)
        #expect(Set(AppCommand.allCases.map(\.title)).count == AppCommand.allCases.count)
    }

    @Test func changesAreSaved() {
        let store = ShortcutStore(defaults: defaults), new = KeyShortcut("y", [.option, .command])
        #expect(store.shortcut(for: .zoomOut) == KeyShortcut("-", .command) && !store.hasChanges)
        store.set(new, for: .zoomOut)
        store.set(nil, for: .export)
        for store in [store, ShortcutStore(defaults: defaults)] {
            #expect(store.shortcut(for: .zoomOut) == new && store.isChanged(.zoomOut))
            #expect(store.command(using: new) == .zoomOut)
            #expect(store.shortcut(for: .export) == nil && store.isChanged(.export))
            #expect(store.shortcut(for: .addTable) == nil && !store.isChanged(.addTable))
        }
        store.restoreAll()
        #expect(!ShortcutStore(defaults: defaults).hasChanges)
        #expect(store.shortcut(for: .export) == AppCommand.export.standardShortcut)
    }

    @Test func shortcutIsTakenFromTheOtherCommand() {
        let store = ShortcutStore(defaults: defaults), left = KeyShortcut("l", .command)
        store.set(left, for: .addTable)
        #expect(store.command(using: left) == .addTable && store.shortcut(for: .rotateLeft) == nil)
        store.set(left, for: .addText)
        #expect(store.command(using: left) == .addText && store.shortcut(for: .addTable) == nil)
        // Going back to the usual one takes it back.
        store.set(left, for: .rotateLeft)
        #expect(store.shortcut(for: .rotateLeft) == left && store.shortcut(for: .addText) == nil)
        #expect(!store.isChanged(.rotateLeft))
    }

    @Test func secondShortcutGoesWithTheUsualOne() {
        let store = ShortcutStore(defaults: defaults), zero = KeyShortcut("0", .command)
        #expect(store.hint(for: .resetView) == " (F or ⌘0)" && store.hint(for: .addTable) == "")
        #expect(store.command(using: zero) == .resetView)
        store.set(zero, for: .toggleGrid)
        #expect(store.hint(for: .resetView) == " (F)")
        store.set(nil, for: .toggleGrid)
        #expect(store.hint(for: .resetView) == " (F or ⌘0)")
        store.set(KeyShortcut("g"), for: .resetView)
        #expect(store.hint(for: .resetView) == " (G)" && store.command(using: zero) == nil)
        store.set(zero, for: .resetView)
        #expect(store.hint(for: .resetView) == " (⌘0)")
    }

    @Test func otherSettingsAreIgnored() {
        defaults.set([
            "zoomIn": "nonsense here", "zoomOut": 3, "export": "leftarrow", "unknown": "command y",
            "addTable": "command y", "addText": "command y",
        ] as [String: Any], forKey: ShortcutStore.key)
        let store = ShortcutStore(defaults: defaults)
        for command in [AppCommand.zoomIn, .zoomOut, .export] { #expect(!store.isChanged(command)) }
        #expect(store.command(using: KeyShortcut("y", .command)) != nil)
        #expect([AppCommand.addTable, .addText].filter { store.shortcut(for: $0) != nil }.count == 1)
    }
}

@MainActor struct ShortcutEditorTests {
    private let store = ShortcutStore(defaults: TemporaryDefaults())
    private let menu: NSMenu
    private let editor: ShortcutEditor

    init() {
        let menu = NSMenu(), item = NSMenuItem(), submenu = NSMenu()
        submenu.addItem(withTitle: "Copy", action: nil, keyEquivalent: "c")
        submenu.addItem(withTitle: "Redo", action: nil, keyEquivalent: "Z")
        item.submenu = submenu
        menu.addItem(item)
        self.menu = menu
        editor = ShortcutEditor(store: store) { menu }
    }

    private func press(_ shortcut: KeyShortcut, for command: AppCommand) {
        editor.record(command)
        editor.press(shortcut)
    }

    @Test func freeShortcutIsUsed() {
        press(KeyShortcut("y", .command), for: .addTable)
        #expect(store.shortcut(for: .addTable) == KeyShortcut("y", .command))
        #expect(editor.recorded == nil && editor.attempt == nil)
        // Its own isn't in the way.
        press(KeyShortcut("y", .command), for: .addTable)
        #expect(editor.attempt == nil)
        // Nothing waits for it.
        editor.press(KeyShortcut("u", .command))
        #expect(store.command(using: KeyShortcut("u", .command)) == nil)
    }

    @Test func escapeCancelsAndDeleteRemoves() {
        press(KeyShortcut(KeyShortcut.escape), for: .export)
        #expect(!store.isChanged(.export) && editor.recorded == nil)
        press(KeyShortcut(KeyShortcut.delete), for: .export)
        #expect(store.shortcut(for: .export) == nil && editor.recorded == nil)
        editor.restore(.export)
        #expect(!store.isChanged(.export))
    }

    @Test func takenShortcutAsksFirst() {
        let left = KeyShortcut("l", .command)
        press(left, for: .addTable)
        #expect(editor.attempt == .init(command: .addTable, shortcut: left, problem: .usedByCommand(.rotateLeft)))
        #expect(editor.attempt?.problem.message(for: left) == "⌘L is used for Rotate Left.")
        #expect(!store.hasChanges)
        editor.useAnyway()
        #expect(store.command(using: left) == .addTable && editor.attempt == nil)
        // The usual one is taken now.
        editor.restore(.rotateLeft)
        #expect(editor.attempt?.problem == .usedByCommand(.addTable))
        editor.restoreAll()
        #expect(!store.hasChanges && editor.attempt == nil)
    }

    @Test func shortcutsOfTheSystemStay() {
        press(KeyShortcut("z", [.shift, .command]), for: .addTable)
        #expect(editor.attempt?.problem == .usedByMenuItem("Redo"))
        editor.useAnyway()
        #expect(!store.hasChanges)
        // However the keyboard names it.
        for shortcut in [KeyShortcut("?", .command), KeyShortcut("/", [.shift, .command])] {
            press(shortcut, for: .addTable)
            #expect(editor.attempt?.problem == .usedByMenuItem("the Help menu") && !store.hasChanges)
        }
        press(KeyShortcut(KeyShortcut.leftArrow, .command), for: .addTable)
        #expect(editor.attempt?.problem == .isForTyping && !store.hasChanges)
    }

    @Test func commandsAreFound() {
        func found(_ text: String) -> [AppCommand] {
            AppCommand.Menu.allCases.flatMap { ShortcutSettings.commands(in: $0, matching: text, store: store) }
        }
        #expect(found("").count == AppCommand.allCases.count)
        #expect(found("palette") == [.newPalette, .editPalette])
        #expect(found("⌘L") == [.rotateLeft])
        #expect(found("fractal").contains(.savePlace) && found("fractal").contains(.showFractal))
        #expect(found("nothing like it").isEmpty)
    }
}

@MainActor struct AppSettingsTests {
    private let defaults = TemporaryDefaults()

    @Test func newWindowIsAsBeforeWithoutSettings() {
        #expect(WindowContent.new(with: defaults) == WindowContent())
        #expect(ExportOptions.new(with: defaults) == ExportOptions())
    }

    @Test func newWindowHasTheSettings() {
        defaults.set("space", forKey: AppSettings.startMode.key)
        defaults.set(false, forKey: AppSettings.showsGraphGrid.key)
        defaults.set(false, forKey: AppSettings.showsSpaceGrid.key)
        defaults.set(true, forKey: AppSettings.showsSurfaceGrid.key)
        defaults.set(true, forKey: AppSettings.isOrthographic.key)
        defaults.set(true, forKey: AppSettings.hasWalls.key)
        defaults.set(4.5, forKey: AppSettings.lineThickness.key)
        defaults.set(FractalPalette.all[3].id, forKey: AppSettings.paletteID.key)
        defaults.set(99.0, forKey: AppSettings.detail.key)
        defaults.set(true, forKey: AppSettings.showsFractalGrid.key)
        defaults.set(false, forKey: AppSettings.showsSmallPicture.key)
        let content = WindowContent.new(with: defaults, palettes: FractalPalette.all)
        #expect(content.mode == .space && !content.isGraphGridShown && !content.isSpaceGridShown)
        #expect(content.isSurfaceGridShown && content.spaceViewport.isOrthographic)
        #expect(content.spaceViewport.hasWalls)
        #expect((content.graphRows + content.spaceRows).map(\.style.thickness) == [4.5, 4.5])
        #expect(content.fractal.palette == FractalPalette.all[3] && content.fractal.detail == 10)
        #expect(content.fractal.isGridShown && content.fractal.isThumbnailHidden)
    }

    @Test func missingChoicesAreTheUsualOnes() {
        defaults.set("hologram", forKey: AppSettings.startMode.key)
        defaults.set("deleted", forKey: AppSettings.paletteID.key)
        defaults.set("text", forKey: AppSettings.showsGraphGrid.key)
        #expect(WindowContent.new(with: defaults, palettes: FractalPalette.all) == WindowContent())
        #expect(!WindowContent().spaceViewport.hasWalls)
    }

    @Test func exportStartsWithTheSettings() {
        defaults.set("jpeg", forKey: AppSettings.exportFormat.key)
        defaults.set(4, forKey: AppSettings.exportSize.key)
        let options = ExportOptions.new(with: defaults)
        #expect(options.format == .jpeg && options.size == .large)
        #expect(AppSettings.ExportAppearance.window.isDark(inDarkWindow: true))
        #expect(!AppSettings.ExportAppearance.light.isDark(inDarkWindow: true))
        #expect(AppSettings.ExportAppearance.dark.isDark(inDarkWindow: false))
    }

    @Test func scrollingZoomsAsFastAsChosen() throws {
        func factor(at speed: Double) throws -> Double {
            let view = GraphInput.InputView()
            var factor = 1.0
            view.input.onZoom = { zoom, _ in factor = zoom }
            view.zoomSpeed = speed
            try view.scroll(y: 40)
            return factor
        }
        let usual = try factor(at: 1)
        #expect(usual != 1)
        #expect(try abs(factor(at: 2) - usual * usual) < 1e-9)
    }
}
