//
//  WindowExporter.swift
//  PlumaPlot
//

import SwiftUI

/// Exports what a window shows, one file at a time, while everything else goes on.
@Observable final class WindowExporter {
    /// Whether it takes long enough to say so.
    private(set) var isProgressShown = false
    var error: (any Error)?
    private(set) var isBusy = false
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Kept for the next export of the window. Missing until there was one.
    @ObservationIgnored private var options: ExportOptions?

    /// Asks what the picture should be like and where to save it first.
    func export(_ scene: ExportScene, name: String, isDark: Bool, in window: NSWindow?) {
        guard !isBusy, let window else { return }
        isBusy = true
        task = Task {
            defer { isBusy = false }
            var options = self.options ?? .new()
            options.isDark = UserDefaults.app.value(of: AppSettings.exportAppearance).isDark(inDarkWindow: isDark)
            let model = ExportModel(scene: scene, options: options)
            // Only one sheet at a time. Canceling the second one leads back to the first, as it was left.
            while await ExportWindow.choose(model, in: window) {
                guard let url = await ExportPanel.choose(
                    name: name, format: model.options.format, in: window
                ) else { continue }
                self.options = model.options
                await write(model.framedScene, to: url, options: model.options)
                return
            }
        }
    }

    func write(_ scene: ExportScene, to url: URL, options: ExportOptions) async {
        let progress = Task {
            try await Task.sleep(for: .milliseconds(500))
            isProgressShown = true
        }
        defer {
            progress.cancel()
            isProgressShown = false
        }
        do {
            let data = try await scene.data(for: options)
            // Nothing is left of an export that was canceled.
            try Task.checkCancellation()
            try await Self.write(data, to: url)
            AccessibilityNotification.Announcement("Exported \(url.lastPathComponent)").post()
        } catch {
            if !Task.isCancelled, !(error is CancellationError) { self.error = error }
        }
    }

    func cancel() { task?.cancel() }

    @concurrent private nonisolated static func write(_ data: Data, to url: URL) async throws {
        try data.write(to: url, options: .atomic)
    }
}

/// Shows how an export goes, on top of the window.
struct ExportProgress: ViewModifier {
    @Bindable var exporter: WindowExporter

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if exporter.isProgressShown {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Exporting…")
                        Button("Cancel") { exporter.cancel() }.controlSize(.small)
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 6)
                    .frame(height: ModeSwitch.height)
                    .background(.regularMaterial, in: .capsule)
                    .accessibilityElement(children: .contain)
                    // Below the switch between the modes.
                    .padding(.top, 12 + ModeSwitch.height + 8)
                }
            }
            .alert(
                "The file couldn’t be exported.",
                isPresented: Binding { exporter.error != nil } set: { if !$0 { exporter.error = nil } },
                presenting: exporter.error
            ) { _ in
                Button("OK") {}
            } message: { error in
                let suggestion = (error as? any LocalizedError)?.recoverySuggestion
                Text([error.localizedDescription, suggestion].compactMap(\.self).joined(separator: " "))
            }
    }
}
