//
//  ShortcutEditor.swift
//  PlumaPlot
//

import AppKit

/// Changes the shortcuts, one at a time, and says what is in the way.
@Observable final class ShortcutEditor {
    enum Problem: Equatable {
        case usedByCommand(AppCommand)
        /// The title of an item of the system.
        case usedByMenuItem(String)
        case isForTyping

        func message(for shortcut: KeyShortcut) -> String {
            switch self {
            case .usedByCommand(let command): "\(shortcut.symbols) is used for \(command.title)."
            case .usedByMenuItem(let title): "\(shortcut.symbols) is used for \(title), and can’t be changed."
            case .isForTyping: "\(shortcut.symbols) is for typing and moving around. Add other modifier keys."
            }
        }
    }

    struct Attempt: Equatable {
        let command: AppCommand
        let shortcut: KeyShortcut
        let problem: Problem
    }

    let store: ShortcutStore
    /// Has the shortcuts of the system's items.
    private let menu: () -> NSMenu?
    /// Waits for keys.
    private(set) var recorded: AppCommand?
    /// What was pressed last, if it can't be used just like that.
    private(set) var attempt: Attempt?

    init(store: ShortcutStore = .shared, menu: @escaping () -> NSMenu? = { NSApp.mainMenu }) {
        self.store = store
        self.menu = menu
    }

    func record(_ command: AppCommand) {
        attempt = nil
        recorded = command
    }

    func cancel() { recorded = nil }

    func remove(_ command: AppCommand) {
        (recorded, attempt) = (nil, nil)
        store.set(nil, for: command)
    }

    /// Goes back to the usual one, unless something is in the way.
    func restore(_ command: AppCommand) {
        if let shortcut = command.standardShortcut { use(shortcut, for: command) } else { remove(command) }
    }

    func restoreAll() {
        (recorded, attempt) = (nil, nil)
        store.restoreAll()
    }

    /// The keys for the command that waits for them.
    func press(_ shortcut: KeyShortcut) {
        guard let recorded else { return }
        switch shortcut {
        case KeyShortcut(KeyShortcut.escape): cancel()
        case KeyShortcut(KeyShortcut.delete): remove(recorded)
        default: use(shortcut, for: recorded)
        }
    }

    private func use(_ shortcut: KeyShortcut, for command: AppCommand) {
        (recorded, attempt) = (nil, nil)
        if let problem = problem(with: shortcut, for: command) {
            attempt = Attempt(command: command, shortcut: shortcut, problem: problem)
        } else {
            store.set(shortcut, for: command)
        }
    }

    /// Takes it from the other command.
    func useAnyway() {
        guard let attempt, case .usedByCommand = attempt.problem else { return }
        self.attempt = nil
        store.set(attempt.shortcut, for: attempt.command)
    }

    func problem(with shortcut: KeyShortcut, for command: AppCommand) -> Problem? {
        if shortcut.isForTyping { return .isForTyping }
        if let other = store.command(using: shortcut) { return other == command ? nil : .usedByCommand(other) }
        if KeyShortcut.helpMenu.contains(shortcut) { return .usedByMenuItem("the Help menu") }
        return menu()?.allItems.first { KeyShortcut($0) == shortcut }.map { .usedByMenuItem($0.title) }
    }
}

private extension NSMenu {
    /// With those of its submenus, which come before the item they belong to.
    var allItems: [NSMenuItem] { items.flatMap { ($0.submenu?.allItems ?? []) + [$0] } }
}
