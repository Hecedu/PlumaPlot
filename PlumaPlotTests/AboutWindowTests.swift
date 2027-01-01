import AppKit
import Testing
@testable import PlumaPlot

/// The licenses ask others to credit the author visibly, so the app has to do it too.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct AboutWindowTests {
    private func texts(in view: NSView) -> [String] {
        let own = (view as? NSTextField)?.stringValue ?? (view as? NSTextView)?.string
        return [own].compactMap(\.self) + view.subviews.flatMap(texts)
    }

    @Test(.enabled(if: HiddenWindows.areWanted)) func showsCreditAndLicense() async throws {
        let old = NSApp.windows.filter(\.isVisible)
        NSApp.orderFrontStandardAboutPanel(nil)
        try await updateWindows(for: .milliseconds(400))
        let window = try #require(NSApp.windows.first { $0.isVisible && !old.contains($0) })
        defer { window.close() }
        let shown = texts(in: try #require(window.contentView))
        #expect(shown.contains("Copyright © 2026 Hector Magana"))
        let credits = try #require(shown.first { $0.hasPrefix("PlumaPlot by Hector Magana") })
        #expect(credits.contains("PlumaPlot App License"))
        #expect(credits.contains("No warranty"))
    }
}
