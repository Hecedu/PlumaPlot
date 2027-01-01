import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct SettingsWindowTests {
    private func open(_ view: some View, size: NSSize? = nil) async throws -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view.withDefaultSettings()))
        window.isReleasedWhenClosed = false
        if let size { window.setContentSize(size) }
        window.makeKeyAndOrderFront(nil)
        try await updateWindows(for: .milliseconds(400))
        return window
    }

    @Test(arguments: SettingsView.Pane.allCases) func paneIsShown(pane: SettingsView.Pane) async throws {
        for isDark in [false, true] {
            let window = try await open(SettingsPane(pane: pane).frame(width: 540))
            window.title = pane.title
            window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            defer { window.close() }
            try await updateWindows(for: .milliseconds(200))
            #expect(try #require(window.contentView).frame.height > 100)
        }
    }

    /// It has the name of the pane, and is as high as what is in it.
    @Test(.enabled(if: HiddenWindows.areWanted)) func windowFitsThePane() async throws {
        let menu = try #require(NSApp.mainMenu?.items.first?.submenu), defaults = UserDefaults.app
        let index = try #require(menu.items.firstIndex { $0.title.hasPrefix("Settings") })
        let old = NSApp.windows, key = SettingsView.Pane.setting.key
        defer { defaults.removeObject(forKey: key) }
        menu.performActionForItem(at: index)
        try await updateWindows(for: .milliseconds(700))
        let window = try #require(NSApp.windows.first { $0.isVisible && !old.contains($0) })
        defer { window.close() }
        var heights: [Double] = []
        for pane in SettingsView.Pane.allCases {
            defaults.set(pane.rawValue, forKey: key)
            try await updateWindows(for: .milliseconds(700))
            #expect(window.title == pane.title)
            #expect(window.toolbar?.items.count == SettingsView.Pane.allCases.count)
            #expect(window.contentLayoutRect.width == 540)
            heights.append(window.contentLayoutRect.height)
        }
        #expect(Set(heights).count == heights.count)
    }

    /// What VoiceOver finds to change or press, from top to bottom.
    private func controls(in window: NSWindow) -> [(role: String, name: String?, spokenValue: String?)] {
        let roles = [
            "AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXSlider", "AXTextField",
        ]
        return window.spokenElements.filter { roles.contains($0.role) }.map { element in
            // In a form, the text next to it names it.
            let title = (element["accessibilityTitleUIElement"] as? NSObject).map(SpokenElement.init)
            return (
                element.role, element.name ?? title?.name ?? title?.text("accessibilityValue"),
                element.text("accessibilityValueDescription")
            )
        }
    }

    @Test(.voiceOver, arguments: SettingsView.Pane.allCases)
    func voiceOverNamesControls(pane: SettingsView.Pane) async throws {
        let window = try await open(SettingsPane(pane: pane).frame(width: 540))
        defer { window.close() }
        let controls = controls(in: window)
        #expect(!controls.isEmpty)
        for control in controls { #expect(control.name != nil, "\(control)") }
        // Rather than the power of two that the slider has.
        if pane == .general {
            #expect(controls.first { $0.name == "Zoom speed" }?.spokenValue == "1 times")
        }
    }

    /// Before the menu bar gets them.
    @Test func keysAreRecorded() async throws {
        let editor = ShortcutEditor(store: ShortcutStore(defaults: TemporaryDefaults()))
        let window = try await open(ShortcutSettings(editor: editor), size: NSSize(width: 540, height: 540))
        defer { window.close() }
        func press(_ key: String, code: UInt16, _ modifiers: NSEvent.ModifierFlags) async throws {
            try window.press(key, code: code, modifiers: modifiers)
            try await updateWindows(for: .milliseconds(100))
        }
        editor.record(.newTab)
        try await updateWindows(for: .milliseconds(200))
        #expect(window.firstResponder is KeyCatcher.CatcherView)
        // Function keys are the same on all keyboards.
        try await press("\u{F708}", code: 96, [.command, .function])
        #expect(editor.store.shortcut(for: .newTab)?.symbols == "⌘F5")
        #expect(editor.recorded == nil && !(window.firstResponder is KeyCatcher.CatcherView))

        editor.record(.newTab)
        try await updateWindows(for: .milliseconds(200))
        try await press("\u{7F}", code: 51, [])
        #expect(editor.store.shortcut(for: .newTab) == nil)

        // Clicking elsewhere ends it.
        editor.record(.newTab)
        try await updateWindows(for: .milliseconds(200))
        window.makeFirstResponder(nil)
        try await updateWindows(for: .milliseconds(100))
        #expect(editor.recorded == nil)
    }
}
