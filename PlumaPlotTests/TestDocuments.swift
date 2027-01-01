import AppKit
import Testing
import UniformTypeIdentifiers
@testable import PlumaPlot

extension NSDocument {
    /// With an empty graph, in a window or tab of its own.
    static func openNew() async throws -> NSDocument {
        let controller = NSDocumentController.shared, old = controller.documents
        controller.newDocument(nil)
        try await updateWindows(for: .milliseconds(500))
        return try #require(controller.documents.first { !old.contains($0) })
    }

    func save(to url: URL, for operation: SaveOperationType = .saveOperation) async throws {
        try await save(to: url, ofType: UTType.plumaPlot.identifier, for: operation)
    }

    /// What a file of it would have, without making it that of the document.
    func savedContent() async throws -> WindowContent {
        let url = URL.temporary("plumaplot")
        defer { try? FileManager.default.removeItem(at: url) }
        try await save(to: url, for: .saveToOperation)
        return try WindowFile.content(from: Data(contentsOf: url))
    }

    /// Nobody is asked about changes.
    func closeWithoutSaving() {
        updateChangeCount(.changeCleared)
        close()
    }
}

extension URL {
    /// Of a file that doesn't exist yet.
    static func temporary(_ pathExtension: String) -> URL {
        FileManager.default.temporaryDirectory.appending(path: "\(UUID()).\(pathExtension)")
    }
}
