//
//  ExportOptions.swift
//  PlumaPlot
//

import SwiftUI
import UniformTypeIdentifiers

nonisolated extension UTType {
    /// The system only knows it by its extension.
    static let stl = UTType(filenameExtension: "stl", conformingTo: .threeDContent)!
}

nonisolated enum ExportFormat: String, CaseIterable, Sendable {
    case png, jpeg, pdf, stl

    var type: UTType {
        switch self {
        case .png: .png
        case .jpeg: .jpeg
        case .pdf: .pdf
        case .stl: .stl
        }
    }

    /// In the list of formats.
    var title: String {
        switch self {
        case .png: "PNG Image"
        case .jpeg: "JPEG Image"
        case .pdf: "PDF Document"
        case .stl: "STL 3D Model"
        }
    }
}

/// How large a picture is, compared to what its shape is for.
nonisolated enum ExportSize: Int, CaseIterable, Sendable {
    case small = 1, medium = 2, large = 4

    /// Graphics chips have a limit, and larger pictures take a lot of memory.
    static let largestSide = 8192.0

    var title: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }

    /// Pixels for each point.
    func scale(for layout: PictureLayout) -> Double {
        let factor = Double(rawValue) / Double(Self.medium.rawValue)
        return min(factor * layout.density, Self.largestSide / max(layout.size.width, layout.size.height, 1))
    }

    func pixels(for layout: PictureLayout) -> CGSize { layout.size.pixels(at: scale(for: layout)) }
}

nonisolated struct ExportOptions: Equatable, Sendable {
    var format = ExportFormat.png
    var size = ExportSize.medium
    var isDark = false
    var shape = PictureShape.window {
        // Each shape starts the way it is mostly used.
        didSet { if shape != oldValue { areSidesSwapped = false } }
    }
    /// Whether width and height have changed places.
    var areSidesSwapped = false
    /// The sides of the custom shape, in pixels.
    var customPixels = CGSize(width: 1600, height: 1200)

    var colorScheme: ColorScheme { isDark ? .dark : .light }

    /// - Parameter window: The part of the window with the picture, in points.
    func layout(in window: CGSize) -> PictureLayout {
        PictureLayout(shape: shape, areSidesSwapped: areSidesSwapped, custom: customPixels, window: window)
    }
}

/// What there is to choose for what is on screen.
nonisolated struct ExportChoices: Equatable, Sendable {
    let mode: AppMode
    /// Whether there is anything to print in 3D.
    let hasModel: Bool

    var formats: [ExportFormat] {
        switch mode {
        case .graph: [.png, .pdf]
        case .space: hasModel ? [.png, .pdf, .stl] : [.png, .pdf]
        case .fractal: [.png, .jpeg]
        }
    }

    /// Lines and text of a graph are sharp at any size in a PDF.
    func hasSize(_ format: ExportFormat) -> Bool {
        switch format {
        case .png, .jpeg: true
        case .pdf: mode == .space
        case .stl: false
        }
    }

    /// What isn't obvious about a format.
    func note(on format: ExportFormat) -> String {
        switch format {
        case .png: "Sharp, for screens and documents."
        case .jpeg: "Smaller files, for photo apps and websites."
        case .pdf:
            mode == .space ? "Numbers and names stay text." : "Lines and text are sharp at any size."
        case .stl:
            "For 3D printing, 100 mm wide. Has all surfaces and solids in the cube. "
                + "Only solids, such as z < 1, have a thickness."
        }
    }
}
