//
//  KeyboardLayout.swift
//  PlumaPlot
//

import AppKit
import Carbon.HIToolbox

/// Which characters the keys of a keyboard have.
struct KeyboardLayout {
    private let data: Data

    /// The one in use, or nil if it isn't a simple one, as for Japanese.
    static var current: KeyboardLayout? {
        TISCopyCurrentKeyboardLayoutInputSource().flatMap { KeyboardLayout($0.takeRetainedValue()) }
    }

    init?(_ source: TISInputSource) {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
    }

    /// The character on the key itself. An accent that waits for a letter isn't in the event.
    func character(for event: NSEvent) -> Character? {
        character(keyCode: event.keyCode, modifiers: event.modifierFlags)
    }

    func character(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Character? {
        var state = 0
        for (flag, key) in [
            (NSEvent.ModifierFlags.shift, shiftKey), (.option, optionKey), (.capsLock, alphaLock),
        ] where modifiers.contains(flag) { state |= key }

        var deadKeys: UInt32 = 0, length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.assumingMemoryBound(to: UCKeyboardLayout.self).baseAddress, keyCode,
                UInt16(kUCKeyActionDown), UInt32(state >> 8 & 0xFF), UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length,
                &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length).first
    }
}
