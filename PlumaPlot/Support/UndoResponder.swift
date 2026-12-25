//
//  UndoResponder.swift
//  PlumaPlot
//

import AppKit

/// Lets Undo and Redo reach the changes of the window while a text field is active.
///
/// A text field has an undo manager of its own for what was typed since it became active. The window
/// only ever asks that one, so everything before would be out of reach until the field is left.
final class UndoResponder: NSResponder, NSMenuItemValidation {
    /// Only its address matters.
    private static let key = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
    private weak var window: NSWindow?
    private var focusObservation: NSKeyValueObservation?

    /// Goes right before the window in the responder chain of its views, once.
    static func install(in window: NSWindow) {
        guard objc_getAssociatedObject(window, key) == nil else { return }
        var last: NSResponder? = window.contentView
        while let next = last?.nextResponder, next !== window { last = next }
        guard let last, last.nextResponder === window else { return }

        let responder = UndoResponder()
        responder.window = window
        responder.nextResponder = window
        last.nextResponder = responder
        // The chain doesn't keep it.
        objc_setAssociatedObject(window, key, responder, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        responder.focusObservation = window.observe(\.firstResponder, options: .initial) { window, _ in
            MainActor.assumeIsolated {
                if let textView = window.firstResponder as? NSTextView {
                    TypingDelegate.install(for: textView)
                }
            }
        }
    }

    /// The active text field comes first, as what was typed there is the latest change.
    private func undoManager(that canChange: KeyPath<UndoManager, Bool>) -> UndoManager? {
        [window?.firstResponder?.undoManager, window?.undoManager]
            .compactMap(\.self).first { $0[keyPath: canChange] }
    }

    @objc func undo(_ sender: Any?) { undoManager(that: \.canUndo)?.undo() }
    @objc func redo(_ sender: Any?) { undoManager(that: \.canRedo)?.redo() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undo):
            let undoManager = undoManager(that: \.canUndo)
            item.title = (undoManager ?? window?.undoManager)?.undoMenuItemTitle ?? item.title
            return undoManager != nil
        case #selector(redo):
            let undoManager = undoManager(that: \.canRedo)
            item.title = (undoManager ?? window?.undoManager)?.redoMenuItemTitle ?? item.title
            return undoManager != nil
        default:
            return true
        }
    }
}

/// Gives a view for longer text an undo manager of its own, like a text field has. SwiftUI makes it
/// use the one of the window, which forgets what was typed once the row is removed.
private final class TypingDelegate: NSObject, NSTextViewDelegate {
    private static let key = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
    private let typing = UndoManager()
    /// Does everything else.
    private weak var original: NSTextViewDelegate?

    static func install(for textView: NSTextView) {
        guard !textView.isFieldEditor, let original = textView.delegate, !(original is TypingDelegate)
        else { return }
        let delegate = TypingDelegate()
        delegate.original = original
        // The view doesn't keep it.
        objc_setAssociatedObject(textView, key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        textView.delegate = delegate
    }

    func undoManager(for view: NSTextView) -> UndoManager? { typing }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || original?.responds(to: selector) == true
    }

    override func forwardingTarget(for selector: Selector!) -> Any? { original }
}

extension UndoManager {
    /// Makes one step of what is registered. Otherwise, all changes during one event are undone
    /// together, such as typing in one row and then removing another.
    func registerStep(named name: String, _ register: () -> Void) {
        // While undoing, there is a group for the step already.
        let isNew = !isUndoing && !isRedoing
        let groupedByEvent = groupsByEvent
        if isNew {
            groupsByEvent = false
            beginUndoGrouping()
        }
        register()
        setActionName(name)
        if isNew {
            endUndoGrouping()
            groupsByEvent = groupedByEvent
        }
    }
}
