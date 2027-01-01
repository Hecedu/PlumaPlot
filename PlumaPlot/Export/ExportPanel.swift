//
//  ExportPanel.swift
//  PlumaPlot
//

import AppKit

/// The system's save panel, for the name and place of a file whose format is known.
enum ExportPanel {
    /// Asks where to save it, in front of the window. Missing if it was canceled.
    static func choose(name: String, format: ExportFormat, in window: NSWindow) async -> URL? {
        let panel = makePanel(name: name, format: format)
        return await panel.beginSheetModal(for: window) == .OK ? panel.url : nil
    }

    static func makePanel(name: String, format: ExportFormat) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = "Export"
        panel.prompt = "Export"
        panel.nameFieldLabel = "Export As:"
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [format.type]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        return panel
    }
}
