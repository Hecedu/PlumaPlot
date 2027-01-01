//
//  PictureShape.swift
//  PlumaPlot
//

import CoreGraphics

/// What a picture is for, which gives it its sides.
nonisolated enum PictureShape: CaseIterable, Sendable {
    case window
    case phone, tablet, laptop, desktop
    case square, portraitPost, story, linkPreview, videoThumbnail, banner
    case slide, classicSlide, a4, letter
    case custom

    struct Group: Identifiable {
        let title: String
        let shapes: [PictureShape]

        var id: String { title }
    }

    /// Those between the first and the last.
    static let groups = [
        Group(title: "Devices", shapes: [.phone, .tablet, .laptop, .desktop]),
        Group(title: "Social Media", shapes: [
            .square, .portraitPost, .story, .linkPreview, .videoThumbnail, .banner,
        ]),
        Group(title: "Documents", shapes: [.slide, .classicSlide, .a4, .letter]),
    ]

    var title: String {
        switch self {
        case .window: "As in Window"
        case .phone: "Phone"
        case .tablet: "Tablet"
        case .laptop: "Laptop"
        case .desktop: "Desktop"
        case .square: "Square"
        case .portraitPost: "Portrait Post"
        case .story: "Story"
        case .linkPreview: "Link Preview"
        case .videoThumbnail: "Video Thumbnail"
        case .banner: "Banner"
        case .slide: "Slide"
        case .classicSlide: "Classic Slide"
        case .a4: "A4"
        case .letter: "US Letter"
        case .custom: "Custom"
        }
    }

    /// Of the sides, for the list. Missing if they aren't always the same.
    var ratio: String? {
        switch self {
        case .window, .custom: nil
        case .phone: "9:19.5"
        case .tablet: "3:4"
        case .laptop: "16:10"
        case .desktop, .videoThumbnail, .slide: "16:9"
        case .square: "1:1"
        case .portraitPost: "4:5"
        case .story: "9:16"
        case .linkPreview: "1.91:1"
        case .banner: "3:1"
        case .classicSlide: "4:3"
        case .a4: "210 × 297 mm"
        case .letter: "8.5 × 11 in"
        }
    }

    /// Missing if they aren't always the same.
    var pixels: CGSize? {
        switch self {
        case .window, .custom: nil
        case .phone: CGSize(width: 1206, height: 2622)
        case .tablet: CGSize(width: 2064, height: 2752)
        case .laptop: CGSize(width: 2880, height: 1800)
        case .desktop: CGSize(width: 3840, height: 2160)
        case .square: CGSize(width: 1080, height: 1080)
        case .portraitPost: CGSize(width: 1080, height: 1350)
        case .story: CGSize(width: 1080, height: 1920)
        case .linkPreview: CGSize(width: 1200, height: 630)
        case .videoThumbnail: CGSize(width: 1280, height: 720)
        case .banner: CGSize(width: 1500, height: 500)
        case .slide: CGSize(width: 1920, height: 1080)
        case .classicSlide: CGSize(width: 1440, height: 1080)
        case .a4: CGSize(width: 2480, height: 3508)
        case .letter: CGSize(width: 2550, height: 3300)
        }
    }

    /// Pixels per point, so that numbers and lines are as large as they should be where it is looked at.
    fileprivate var density: Double {
        switch self {
        case .phone: 3
        // A page has 72 points per inch, and printers want 300 pixels.
        case .a4, .letter: 300 / 72
        default: 2
        }
    }

    var canSwapSides: Bool { self != .window && self != .square }

    /// The parts of the height at the top and the bottom that something else goes over: the clock and
    /// buttons of a locked phone, which is an estimate, or the name and buttons of a story.
    fileprivate var covered: (top: Double, bottom: Double) {
        switch self {
        case .phone: (0.27, 0.12)
        case .story: (250.0 / 1920, 250.0 / 1920)
        default: (0, 0)
        }
    }

    /// About what goes over it, unless it is on its side. Missing if nothing does.
    var note: String? {
        switch self {
        case .phone: "The clock and buttons of a locked phone cover about the shaded parts."
        case .story: "Names and buttons cover the shaded parts of a story."
        default: nil
        }
    }
}

/// The sides of a picture, before choosing how large it gets.
nonisolated struct PictureLayout: Equatable, Sendable {
    /// In points, which numbers and lines are measured in.
    let size: CGSize
    /// Pixels per point at medium size.
    let density: Double
    /// How much is covered at the top and the bottom, in points.
    var coveredTop = 0.0
    var coveredBottom = 0.0

    var hasCoveredParts: Bool { coveredTop > 0 || coveredBottom > 0 }

    /// Typed sizes, in pixels.
    static let customSideRange = 16.0...ExportSize.largestSide

    /// - Parameter areSidesSwapped: Whether width and height change places. Not for custom sides, which can
    ///   do that by themselves.
    /// - Parameter window: The part of the window with the picture, in points.
    init(shape: PictureShape, areSidesSwapped: Bool, custom: CGSize, window: CGSize) {
        if shape == .custom {
            let pixels = CGSize(
                width: Double(custom.width).rounded().clamped(to: Self.customSideRange),
                height: Double(custom.height).rounded().clamped(to: Self.customSideRange)
            )
            // Nobody knows where it is looked at, so numbers take up about as much of any size.
            density = (pixels.width * pixels.height).squareRoot() / 600
            size = pixels / density
        } else {
            density = shape.density
            let size = shape.pixels.map { $0 / shape.density } ?? window
            if areSidesSwapped, shape.canSwapSides {
                // On its side, something else is covered.
                self.size = CGSize(width: size.height, height: size.width)
            } else {
                self.size = size
                coveredTop = shape.covered.top * size.height
                coveredBottom = shape.covered.bottom * size.height
            }
        }
    }
}
