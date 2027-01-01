//
//  GraphDocument.swift
//  PlumaPlot
//

import AppKit
import Combine
import SwiftUI
import Synchronization
import UniformTypeIdentifiers

nonisolated extension UTType {
    /// Declared in Info.plist.
    static let plumaPlot = UTType(exportedAs: "B-Llage.PlumaPlot.graph")
}

/// A file, between the system and its window. The window tells what is in it now, and the system asks for that
/// when it saves, from any thread.
nonisolated final class GraphDocument: ReferenceFileDocument {
    static var readableContentTypes: [UTType] { [.plumaPlot] }

    /// What the window starts with.
    let opened: WindowContent

    private struct State {
        var current: WindowContent
        /// The last one that the system asked for.
        var saved: WindowContent
    }

    private let state: Mutex<State>

    init(_ content: WindowContent = WindowContent()) {
        opened = content
        state = Mutex(State(current: content, saved: content))
    }

    convenience init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.init(try WindowFile.content(from: data))
    }

    func snapshot(contentType: UTType) throws -> WindowContent {
        state.withLock {
            $0.saved = $0.current
            return $0.current
        }
    }

    func fileWrapper(snapshot: WindowContent, configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try WindowFile.data(for: snapshot))
    }

    /// Tells the system that there is something to save, which it only knows by itself of what can be undone.
    /// Closing a new window doesn't ask to keep what was only looked at.
    @MainActor func update(to content: WindowContent, in window: NSWindow?) {
        let (last, saved) = state.withLock {
            let last = $0.current
            $0.current = content
            return (last, $0.saved)
        }
        guard content != last, content != saved,
              let document = window?.windowController?.document as? NSDocument else { return }
        if !content.hasSameWork(as: last) {
            document.updateChangeCount(.changeDone)
        } else if document.fileURL != nil, !document.hasUnautosavedChanges {
            // Locked files don't ask about these either.
            document.updateChangeCount(.changeDiscardable)
        }
    }
}
