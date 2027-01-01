//
//  KeyShortcut.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// A key, and the modifier keys to hold with it.
nonisolated struct KeyShortcut: Hashable, Sendable {
    struct Modifiers: OptionSet, Hashable, Sendable {
        let rawValue: Int

        static let control = Self(rawValue: 1), option = Self(rawValue: 2)
        static let shift = Self(rawValue: 4), command = Self(rawValue: 8)

        typealias Key = (
            modifier: Self, symbol: String, name: String, eventFlag: NSEvent.ModifierFlags,
            eventModifier: EventModifiers
        )

        /// In the order in which they are always written.
        static let allKeys: [Key] = [
            (.control, "⌃", "Control", .control, .control), (.option, "⌥", "Option", .option, .option),
            (.shift, "⇧", "Shift", .shift, .shift), (.command, "⌘", "Command", .command, .command),
        ]
        /// Those to hold, in that order.
        var keys: [Key] { Self.allKeys.filter { contains($0.modifier) } }

        init(rawValue: Int) { self.rawValue = rawValue }

        init(_ flags: NSEvent.ModifierFlags) {
            self.init(Self.allKeys.filter { flags.contains($0.eventFlag) }.map(\.modifier))
        }
    }

    /// Letters are small ones. Those without a character have the one that AppKit gives them.
    let key: Character
    let modifiers: Modifiers

    init(_ key: Character, _ modifiers: Modifiers = []) {
        self.key = Character(key.lowercased())
        self.modifiers = modifiers
    }

    var keyboardShortcut: KeyboardShortcut {
        KeyboardShortcut(KeyEquivalent(key), modifiers: EventModifiers(modifiers.keys.map(\.eventModifier)))
    }

    // MARK: Keys without a character

    private struct SpecialKey {
        let key: Character
        let symbol: String
        let name: String
        /// Does something in a text field or a window, so that it needs more modifiers.
        var isForTyping = true

        var savedName: String { name.lowercased().replacing(" ", with: "") }
    }

    static let upArrow: Character = "\u{F700}", downArrow: Character = "\u{F701}"
    static let leftArrow: Character = "\u{F702}", rightArrow: Character = "\u{F703}"
    static let delete: Character = "\u{8}", escape: Character = "\u{1B}"
    /// Opens the Help menu in all apps. AppKit takes it away from any other item. Some keyboards may not tell
    /// what the key types with Shift.
    static let helpMenu = [Self("?", .command), Self("/", [.shift, .command])]

    private static let specialKeys = [
        SpecialKey(key: upArrow, symbol: "↑", name: "Up Arrow"),
        SpecialKey(key: downArrow, symbol: "↓", name: "Down Arrow"),
        SpecialKey(key: leftArrow, symbol: "←", name: "Left Arrow"),
        SpecialKey(key: rightArrow, symbol: "→", name: "Right Arrow"),
        SpecialKey(key: delete, symbol: "⌫", name: "Delete"),
        SpecialKey(key: "\u{F728}", symbol: "⌦", name: "Forward Delete"),
        SpecialKey(key: "\r", symbol: "↩", name: "Return"),
        SpecialKey(key: "\t", symbol: "⇥", name: "Tab"),
        SpecialKey(key: escape, symbol: "⎋", name: "Escape"),
        SpecialKey(key: " ", symbol: "Space", name: "Space"),
        SpecialKey(key: "\u{F729}", symbol: "↖", name: "Home"),
        SpecialKey(key: "\u{F72B}", symbol: "↘", name: "End"),
        SpecialKey(key: "\u{F72C}", symbol: "⇞", name: "Page Up"),
        SpecialKey(key: "\u{F72D}", symbol: "⇟", name: "Page Down"),
    ] + (1...20).map { number in
        SpecialKey(
            key: Character(Unicode.Scalar(UInt32(0xF703 + number))!), symbol: "F\(number)", name: "F\(number)",
            isForTyping: false
        )
    }

    private var specialKey: SpecialKey? { Self.specialKeys.first { $0.key == key } }

    // MARK: Text

    /// As in menus, such as ⇧⌘E.
    var symbols: String {
        let key = specialKey?.symbol ?? (key == "-" ? "−" : key.uppercased())
        return modifiers.keys.map(\.symbol).joined() + key
    }

    /// For VoiceOver, which doesn't know all of the symbols.
    var spokenText: String {
        let names: [Character: String] = [
            "-": "Minus", "=": "Equals", "+": "Plus", "'": "Apostrophe", ",": "Comma", ".": "Period",
            "/": "Slash", "?": "Question Mark", ";": "Semicolon", "\\": "Backslash", "`": "Grave Accent",
        ]
        let key = specialKey?.name ?? names[key] ?? key.uppercased()
        return (modifiers.keys.map(\.name) + [key]).joined(separator: " ")
    }

    /// For the settings, such as “shift command e”.
    var savedText: String {
        let key = specialKey?.savedName ?? String(key)
        return (modifiers.keys.map { $0.name.lowercased() } + [key]).joined(separator: " ")
    }

    init?(savedText: String) {
        var parts = savedText.split(separator: " ").map(String.init)
        guard let last = parts.popLast() else { return nil }
        var modifiers: Modifiers = []
        for part in parts {
            guard let key = Modifiers.allKeys.first(where: { $0.name.lowercased() == part })
            else { return nil }
            modifiers.insert(key.modifier)
        }
        if let special = Self.specialKeys.first(where: { $0.savedName == last }) {
            self.init(special.key, modifiers)
        } else if last.count == 1, let key = last.first {
            self.init(key, modifiers)
        } else {
            return nil
        }
    }

    // MARK: Events

    /// What was pressed. Missing if it isn't a key with something on it.
    init?(_ event: NSEvent) {
        let flags = event.modifierFlags
        if let special = event.specialKey {
            self.init(plain: Character(special.unicodeScalar), shifted: nil, modifiers: Modifiers(flags))
            return
        }
        // Some keyboards have other letters with Command, such as Latin ones on a Greek keyboard.
        guard let plain = event.characters(byApplyingModifiers: flags.intersection(.command))?.first else { return nil }
        self.init(
            plain: plain, shifted: event.characters(byApplyingModifiers: .shift)?.first,
            modifiers: Modifiers(flags)
        )
    }

    /// - Parameters:
    ///   - plain: What the key types without Shift.
    ///   - shifted: What it types with Shift.
    init?(plain: Character, shifted: Character?, modifiers: Modifiers) {
        var modifiers = modifiers
        // The key itself types another character than the one that menus know it by.
        let plain = plain == "\u{7F}" ? Self.delete : plain == "\u{19}" ? "\t" : plain == "\u{3}" ? "\r" : plain
        if Self.specialKeys.contains(where: { $0.key == plain }) {
            self.init(plain, modifiers)
            return
        }
        guard let scalar = plain.unicodeScalars.first, scalar.value > 0x20,
              !(0xF700...0xF8FF).contains(scalar.value) else { return nil }
        // ⌘? rather than ⇧⌘/, but ⇧⌘1 rather than ⌘!.
        if modifiers.contains(.shift), !plain.isLetter, !plain.isNumber, let shifted, shifted != plain,
           shifted.unicodeScalars.first.map({ $0.value > 0x20 }) == true {
            modifiers.remove(.shift)
            self.init(shifted, modifiers)
        } else {
            self.init(plain, modifiers)
        }
    }

    /// That of a menu item. Missing if it has none, or one with the Globe key.
    init?(_ item: NSMenuItem) {
        let flags = item.keyEquivalentModifierMask
        guard let key = item.keyEquivalent.first, !flags.contains(.function) else { return nil }
        var modifiers = Modifiers(flags)
        // A capital letter stands for Shift.
        if key.isUppercase { modifiers.insert(.shift) }
        self.init(key == "\u{7F}" ? Self.delete : key, modifiers)
    }

    /// Whether it would keep a key from doing what it does in text and windows. Letters are fine, as text fields
    /// get those first.
    var isForTyping: Bool {
        guard let specialKey, specialKey.isForTyping else { return false }
        guard modifiers.contains(.command) || modifiers.contains(.control) else { return true }
        switch key {
        case "\r", " ": return false
        // ⇧⌘⌫ does nothing in text.
        case Self.delete: return modifiers == .command || modifiers == .control
        case "\t", Self.escape: return !modifiers.contains(.command)
        // These also select text, with Shift.
        default: return modifiers.isDisjoint(with: .option) && !modifiers.isSuperset(of: [.control, .command])
        }
    }
}
