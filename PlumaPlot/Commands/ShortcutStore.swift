//
//  ShortcutStore.swift
//  PlumaPlot
//

import SwiftUI

/// The keyboard shortcut of each command. All windows and menus share them, and changes are saved right away.
@Observable final class ShortcutStore {
    static let shared = ShortcutStore(defaults: .app)
    nonisolated static let key = "KeyboardShortcuts"

    /// Only those that were changed. An empty one was removed.
    private var changes: [AppCommand: KeyShortcut?] = [:]
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        var used: Set<KeyShortcut> = []
        for (name, value) in (defaults.dictionary(forKey: Self.key) ?? [:]).sorted(by: { $0.key < $1.key }) {
            guard let command = AppCommand(rawValue: name), let text = value as? String else { continue }
            if text.isEmpty {
                changes.updateValue(nil, forKey: command)
            } else if let shortcut = KeyShortcut(savedText: text), !shortcut.isForTyping,
                      used.insert(shortcut).inserted {
                changes.updateValue(shortcut, forKey: command)
            }
        }
    }

    // MARK: Reading

    /// Missing if it has none, also when its usual one was given to another command.
    func shortcut(for command: AppCommand) -> KeyShortcut? {
        if let change = changes[command] { return change }
        return command.standardShortcut.flatMap { changes.values.contains($0) ? nil : $0 }
    }

    /// The other one that works as well.
    func secondShortcut(for command: AppCommand) -> KeyShortcut? {
        guard let second = command.secondShortcut, shortcut(for: command) == command.standardShortcut,
              !changes.values.contains(second) else { return nil }
        return second
    }

    /// Those that work, the one in the menu first.
    func shortcuts(for command: AppCommand) -> [KeyShortcut] {
        [shortcut(for: command), secondShortcut(for: command)].compactMap(\.self)
    }

    func command(using shortcut: KeyShortcut) -> AppCommand? {
        AppCommand.allCases.first { shortcuts(for: $0).contains(shortcut) }
    }

    /// Whether it differs from the usual one.
    func isChanged(_ command: AppCommand) -> Bool { shortcut(for: command) != command.standardShortcut }
    var hasChanges: Bool { !changes.isEmpty }

    /// Goes after what a tooltip says, such as “ (⌘0 or F)”.
    func hint(for command: AppCommand) -> String {
        let shortcuts = shortcuts(for: command).map(\.symbols)
        return shortcuts.isEmpty ? "" : " (\(shortcuts.joined(separator: " or ")))"
    }

    // MARK: Changing

    /// Takes it from any other command, which has none then.
    func set(_ shortcut: KeyShortcut?, for command: AppCommand) {
        if let shortcut {
            for (other, change) in changes where other != command && change == shortcut {
                changes.updateValue(nil, forKey: other)
            }
        }
        if shortcut == command.standardShortcut {
            changes[command] = nil
        } else {
            changes.updateValue(shortcut, forKey: command)
        }
        save()
    }

    func restoreAll() {
        changes = [:]
        save()
    }

    private func save() {
        defaults.set(
            changes.isEmpty ? nil : Dictionary(uniqueKeysWithValues: changes.map { command, shortcut in
                (command.rawValue, shortcut?.savedText ?? "")
            }),
            forKey: Self.key
        )
        // After the views know of it.
        Task { NSApp.mainMenu?.updateSubmenus() }
    }
}

private extension NSMenu {
    /// SwiftUI only updates menus when they open, but new shortcuts should work before that.
    func updateSubmenus() {
        for menu in items.compactMap(\.submenu) {
            menu.delegate?.menuNeedsUpdate?(menu)
            menu.updateSubmenus()
        }
    }
}

// MARK: - Views

extension View {
    /// The one that the command has now, if any.
    func shortcut(for command: AppCommand) -> some View {
        keyboardShortcut(ShortcutStore.shared.shortcut(for: command)?.keyboardShortcut)
    }

    /// The one that the menu bar doesn't have.
    func secondShortcut(for command: AppCommand) -> some View {
        keyboardShortcut(ShortcutStore.shared.secondShortcut(for: command)?.keyboardShortcut)
    }

    /// A tooltip that ends with the shortcuts of the command that does the same, if there is one.
    func help(_ text: String, for command: AppCommand?) -> some View {
        help(text + (command.map(ShortcutStore.shared.hint) ?? ""))
    }
}
