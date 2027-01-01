//
//  WindowReader.swift
//  PlumaPlot
//

import AppKit
import SwiftUI

/// The window a view is in. Unlike the key window, it is there while the app is in the background,
/// and is the right one when several are open.
@MainActor final class WindowReference {
    fileprivate(set) weak var window: NSWindow?

    /// For everything but the typing in the active text field, which has its own.
    var undoManager: UndoManager? { window?.undoManager }

    /// Makes the active text field forget what was typed, once it can be undone in the window.
    func forgetTyping() {
        guard let typing = activeField?.undoManager, typing !== undoManager else { return }
        typing.removeAllActions()
    }

    /// The field that has the focus, if any, or what edits its text.
    var activeField: MathKeyTarget? {
        if let editor = window?.firstResponder as? NSTextView, !editor.isEditable { return nil }
        return window?.firstResponder as? MathKeyTarget
    }
}

/// Goes in a view's background to keep track of its window.
struct WindowReader: NSViewRepresentable {
    let reference: WindowReference
    var onChange: (NSWindow?) -> Void = { _ in }

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.reference = reference
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        fileprivate var reference: WindowReference?
        fileprivate var onChange: (NSWindow?) -> Void = { _ in }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            reference?.window = window
            onChange(window)
            // Once the window is complete.
            Task { [weak self] in
                if let window = self?.window { UndoResponder.install(in: window) }
            }
        }
    }
}
