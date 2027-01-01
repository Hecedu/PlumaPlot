import AppKit
import Testing
@testable import PlumaPlot

/// Only when the tests are supposed to run without showing anything.
@MainActor @Suite(.serialized, .takesTurnsWithWindows, .enabled(if: HiddenWindows.areWanted))
struct HiddenWindowsTests {
    @Test func windowsStayTransparentButHaveTheFocus() {
        let window = NSWindow(size: CGSize(width: 200, height: 100))
        window.makeKeyAndOrderFront(nil)
        window.alphaValue = 1
        #expect(window.isVisible && window.alphaValue == 0 && window.ignoresMouseEvents)
        #expect(window.isKeyWindow && NSApp.keyWindow === window)
        window.close()
        #expect(!window.isKeyWindow && NSApp.keyWindow !== window)
    }

    @Test func appStaysInTheBackground() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        #expect(NSApp.activationPolicy() == .accessory)
        #expect(!NSRunningApplication.current.isActive)
        #expect(NSApp.windows.allSatisfy { $0.alphaValue == 0 })
    }

    /// Another process draws them, so they would be there even though the window isn't.
    @Test(.timeLimit(.minutes(1))) func panelsAreCanceled() async throws {
        let window = NSWindow(size: CGSize(width: 200, height: 100))
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        let count = HiddenWindows.preventedPanelCount
        for panel in [NSSavePanel(), NSOpenPanel()] {
            // No other class takes over what is prevented here.
            for name in ["beginSheetModalForWindow:completionHandler:", "beginWithCompletionHandler:", "runModal"] {
                let selector = NSSelectorFromString(name)
                try #require(
                    class_getMethodImplementation(type(of: panel), selector)
                        == class_getMethodImplementation(NSSavePanel.self, selector),
                    "\(type(of: panel)) \(name)"
                )
            }
            #expect(await panel.beginSheetModal(for: window) == .cancel)
            #expect(!panel.isVisible && window.attachedSheet == nil)
        }
        #expect(HiddenWindows.preventedPanelCount == count + 2)
    }

    /// Its picture would be on screen even though the window isn't.
    @Test func nothingIsDragged() throws {
        guard #available(macOS 27, *) else { return }
        let count = HiddenWindows.preventedDragCount
        let session = NSView().beginDraggingSession(
            items: [], gesture: NSPanGestureRecognizer(), source: Source()
        )
        #expect(session == nil && HiddenWindows.preventedDragCount == count + 1)
    }

    private final class Source: NSObject, NSDraggingSource {
        func draggingSession(
            _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
        ) -> NSDragOperation { [] }
    }
}
