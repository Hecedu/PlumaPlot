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
        guard let typing = activeTextEditor?.undoManager, typing !== undoManager else { return }
        typing.removeAllActions()
    }

    /// Edits the text field that has the focus, if any.
    var activeTextEditor: NSTextView? {
        guard let editor = window?.firstResponder as? NSTextView, editor.isEditable else { return nil }
        return editor
    }
}

/// Goes in a view's background to keep track of its window.
struct WindowReader: NSViewRepresentable {
    let reference: WindowReference

    func makeNSView(context: Context) -> ReaderView {
        ReaderView(reference: reference)
    }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        private let reference: WindowReference

        init(reference: WindowReference) {
            self.reference = reference
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            reference.window = window
            // Once the window is complete.
            Task { [weak self] in
                if let window = self?.window { UndoResponder.install(in: window) }
            }
        }
    }
}
