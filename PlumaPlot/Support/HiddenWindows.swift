//
//  HiddenWindows.swift
//  PlumaPlot
//

#if DEBUG
import AppKit
import ObjectiveC

/// Runs the tests without disturbing whoever uses the computer.
///
/// All windows, menus and popovers are transparent and ignore the mouse. The app never becomes active, but
/// it and its windows behave as if they had the keyboard focus, as many tests need that. Nothing can be
/// dragged out of a view, as the system shows its picture on its own, next to the mouse. Panels to open and
/// save files are canceled right away, as another process draws them. So are the sheets before them, unless
/// a test wants to go on.
///
/// To see the windows, turn off `HIDE_WINDOWS` in Product > Scheme > Edit Scheme > Test > Arguments.
enum HiddenWindows {
    nonisolated static let areWanted = ProcessInfo.processInfo.environment["HIDE_WINDOWS"] == "1"

    /// The window that believes it has the keyboard focus.
    fileprivate(set) static weak var keyWindow: NSWindow?

    /// How often something would have been dragged.
    private(set) static var preventedDragCount = 0

    /// How often a panel to open or save a file would have been shown.
    fileprivate(set) static var preventedPanelCount = 0

    /// How often the sheet for an export would have been shown, and how often it goes on to the panel.
    fileprivate(set) static var preventedExportSheetCount = 0
    static var acceptedExportSheetCount = 0
    /// Whether to open it after all, as transparent as any other window.
    static var opensExportSheets = false

    /// Has to be called before there are any windows.
    static func installIfWanted() {
        guard areWanted else { return }
        // Doesn't open the files that were open in the app last, nor remember those of the tests.
        let domain = UserDefaults.argumentDomain
        UserDefaults.standard.setVolatileDomain(
            UserDefaults.standard.volatileDomain(forName: domain)
                .merging(["ApplePersistenceIgnoreState": true]) { $1 },
            forName: domain
        )
        // No icon in the Dock either.
        NSApplication.shared.setActivationPolicy(.accessory)
        exchange(NSApplication.self, [
            "setActivationPolicy:": #selector(NSApplication.hidden_setActivationPolicy(_:)),
            "activate": #selector(NSApplication.hidden_activate),
            "activateIgnoringOtherApps:": #selector(NSApplication.hidden_activateIgnoring(_:)),
            "isActive": #selector(NSApplication.hidden_isActive),
            "keyWindow": #selector(NSApplication.hidden_keyWindow),
            "mainWindow": #selector(NSApplication.hidden_mainWindow),
        ])
        exchange(NSWindow.self, [
            "initWithContentRect:styleMask:backing:defer:":
                #selector(NSWindow.hidden_init(contentRect:styleMask:backing:defer:)),
            "setAlphaValue:": #selector(NSWindow.hidden_setAlphaValue(_:)),
            "orderFront:": #selector(NSWindow.hidden_orderFront(_:)),
            "orderFrontRegardless": #selector(NSWindow.hidden_orderFrontRegardless),
            "orderWindow:relativeTo:": #selector(NSWindow.hidden_order(_:relativeTo:)),
            "makeKeyAndOrderFront:": #selector(NSWindow.hidden_makeKeyAndOrderFront(_:)),
            "makeKeyWindow": #selector(NSWindow.hidden_makeKey),
            "isKeyWindow": #selector(NSWindow.hidden_isKeyWindow),
            "isMainWindow": #selector(NSWindow.hidden_isMainWindow),
            "close": #selector(NSWindow.hidden_close),
            "beginSheet:completionHandler:": #selector(NSWindow.hidden_beginSheet(_:completion:)),
            "beginDraggingSessionWithItems:event:source:":
                #selector(NSWindow.hidden_beginDraggingSession(items:event:source:)),
        ])
        exchange(NSView.self, [
            "beginDraggingSessionWithItems:event:source:":
                #selector(NSView.hidden_beginDraggingSession(items:event:source:)),
        ])
        exchange(NSSavePanel.self, [
            "beginSheetModalForWindow:completionHandler:":
                #selector(NSSavePanel.hidden_beginSheet(for:completion:)),
            "beginWithCompletionHandler:": #selector(NSSavePanel.hidden_begin(completion:)),
            "runModal": #selector(NSSavePanel.hidden_runModal),
        ])
        if #available(macOS 27, *) {
            exchange(NSView.self, [
                "beginDraggingSessionWithItems:gesture:source:":
                    #selector(NSView.hidden_beginDraggingSession(items:gesture:source:)),
            ])
        }
    }

    fileprivate static func preventDrag() -> NSDraggingSession? {
        preventedDragCount += 1
        return nil
    }

    fileprivate static func cancelPanel(_ completion: @escaping (Int) -> Void) {
        preventedPanelCount += 1
        DispatchQueue.main.async { completion(NSApplication.ModalResponse.cancel.rawValue) }
    }

    private static func exchange(_ type: AnyClass, _ methods: [String: Selector]) {
        for (name, replacement) in methods {
            guard let old = class_getInstanceMethod(type, NSSelectorFromString(name)),
                  let new = class_getInstanceMethod(type, replacement)
            else { fatalError("AppKit has no \(name)") }
            method_exchangeImplementations(old, new)
        }
    }
}

// Each of these takes the place of the method it is named after. Calling it from here calls AppKit's.

private extension NSApplication {
    @objc func hidden_setActivationPolicy(_ policy: Int) -> Bool { true }
    @objc func hidden_activate() {}
    @objc func hidden_activateIgnoring(_ otherApps: Bool) {}
    @objc func hidden_isActive() -> Bool { true }
    @objc func hidden_keyWindow() -> NSWindow? { HiddenWindows.keyWindow }
    @objc func hidden_mainWindow() -> NSWindow? { HiddenWindows.keyWindow }
}

private extension NSView {
    @objc func hidden_beginDraggingSession(
        items: NSArray, event: NSEvent, source: AnyObject
    ) -> NSDraggingSession? { HiddenWindows.preventDrag() }

    @objc func hidden_beginDraggingSession(
        items: NSArray, gesture: NSGestureRecognizer, source: AnyObject
    ) -> NSDraggingSession? { HiddenWindows.preventDrag() }
}

private extension NSSavePanel {
    // They don't call each other, as that would show AppKit's.
    @objc func hidden_beginSheet(for window: NSWindow, completion: @escaping (Int) -> Void) {
        HiddenWindows.cancelPanel(completion)
    }

    @objc func hidden_begin(completion: @escaping (Int) -> Void) { HiddenWindows.cancelPanel(completion) }

    @objc func hidden_runModal() -> Int {
        HiddenWindows.preventedPanelCount += 1
        return NSApplication.ModalResponse.cancel.rawValue
    }
}

private extension NSWindow {
    @objc func hidden_beginDraggingSession(
        items: NSArray, event: NSEvent, source: AnyObject
    ) -> NSDraggingSession? { HiddenWindows.preventDrag() }

    func hide() {
        hidden_setAlphaValue(0)
        ignoresMouseEvents = true
    }

    func takeFocus() {
        guard canBecomeKey, HiddenWindows.keyWindow !== self else { return }
        let last = HiddenWindows.keyWindow
        HiddenWindows.keyWindow = self
        last?.resignKey()
        becomeKey()
        becomeMain()
    }

    @objc func hidden_init(
        contentRect: NSRect, styleMask: UInt, backing: UInt, defer isDeferred: Bool
    ) -> NSWindow {
        let window = hidden_init(
            contentRect: contentRect, styleMask: styleMask, backing: backing, defer: isDeferred
        )
        window.hide()
        return window
    }

    @objc func hidden_setAlphaValue(_ value: CGFloat) { hidden_setAlphaValue(0) }

    @objc func hidden_orderFront(_ sender: Any?) {
        hide()
        hidden_orderFront(sender)
    }

    @objc func hidden_orderFrontRegardless() {
        hide()
        hidden_orderFrontRegardless()
    }

    @objc func hidden_order(_ place: Int, relativeTo other: Int) {
        hide()
        hidden_order(place, relativeTo: other)
    }

    @objc func hidden_makeKeyAndOrderFront(_ sender: Any?) {
        hide()
        hidden_orderFront(sender)
        takeFocus()
    }

    @objc func hidden_beginSheet(_ sheet: NSWindow, completion: ((Int) -> Void)?) {
        guard sheet is ExportWindow, !HiddenWindows.opensExportSheets
        else { return hidden_beginSheet(sheet, completion: completion) }
        HiddenWindows.preventedExportSheetCount += 1
        let isAccepted = HiddenWindows.acceptedExportSheetCount > 0
        if isAccepted { HiddenWindows.acceptedExportSheetCount -= 1 }
        let response: NSApplication.ModalResponse = isAccepted ? .OK : .cancel
        DispatchQueue.main.async { completion?(response.rawValue) }
    }

    @objc func hidden_makeKey() { takeFocus() }
    @objc func hidden_isKeyWindow() -> Bool { HiddenWindows.keyWindow === self }
    @objc func hidden_isMainWindow() -> Bool { HiddenWindows.keyWindow === self }

    @objc func hidden_close() {
        if HiddenWindows.keyWindow === self {
            HiddenWindows.keyWindow = nil
            resignKey()
        }
        hidden_close()
    }
}
#endif
