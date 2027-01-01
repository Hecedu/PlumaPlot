//
//  PaletteLibrary.swift
//  PlumaPlot
//

import Foundation

/// A change to one's own palettes that can be undone.
nonisolated enum PaletteChange {
    case insert(FractalPalette, at: Int)
    case remove(FractalPalette.ID)
    case rename(FractalPalette.ID, String)
    case recolor(FractalPalette.ID, [Int])
}

/// The palettes that come with the app, and one's own. All windows share them, and they are saved with
/// each change.
@Observable final class PaletteLibrary {
    static let shared = PaletteLibrary(defaults: .app)
    nonisolated static let key = "CustomPalettes"

    /// Oldest first.
    private(set) var custom: [FractalPalette] { didSet { save() } }
    private let defaults: UserDefaults

    var all: [FractalPalette] { FractalPalette.all + custom }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        custom = Self.saved(in: defaults)
    }

    /// One's own, as they are after a launch. From any thread, for new documents.
    nonisolated static func saved(in defaults: UserDefaults) -> [FractalPalette] {
        var ids = Set(FractalPalette.all.map(\.id))
        return (defaults.array(forKey: key) ?? []).compactMap(palette).filter { ids.insert($0.id).inserted }
    }

    /// With a number after the name if there is one with that name already. It isn't in the library yet.
    func copy(of palette: FractalPalette, named name: String) -> FractalPalette {
        FractalPalette(
            id: UUID().uuidString, name: name.madeUnique(among: all.map(\.name)), stops: palette.stops
        )
    }

    /// Returns the change that reverses this one, or nil if there is nothing to change.
    func apply(_ change: PaletteChange) -> PaletteChange? {
        switch change {
        case .insert(let palette, let index):
            guard !all.contains(where: { $0.id == palette.id }) else { return nil }
            custom.insert(palette, at: min(index, custom.count))
            return .remove(palette.id)

        case .remove(let id):
            guard let index = custom.firstIndex(where: { $0.id == id }) else { return nil }
            return .insert(custom.remove(at: index), at: index)

        case .rename(let id, let name):
            guard let index = custom.firstIndex(where: { $0.id == id }), custom[index].name != name,
                  !name.isBlankName else { return nil }
            let old = custom[index]
            custom[index] = FractalPalette(id: id, name: name, stops: old.stops)
            return .rename(id, old.name)

        case .recolor(let id, let stops):
            guard let index = custom.firstIndex(where: { $0.id == id }), custom[index].stops != stops,
                  FractalPalette.areValid(stops) else { return nil }
            let old = custom[index]
            custom[index] = FractalPalette(id: id, name: old.name, stops: stops)
            return .recolor(id, old.stops)
        }
    }

    // MARK: Saving

    private func save() {
        defaults.set(
            custom.map { ["id": $0.id, "name": $0.name, "colors": $0.stops] as [String: Any] },
            forKey: Self.key
        )
    }

    /// Nil if it can't be read.
    private nonisolated static func palette(from saved: Any) -> FractalPalette? {
        guard let saved = saved as? [String: Any], let id = saved["id"] as? String,
              let name = saved["name"] as? String, !name.isBlankName,
              let stops = saved["colors"] as? [Int], FractalPalette.areValid(stops) else { return nil }
        return FractalPalette(id: id, name: name, stops: stops)
    }
}
