import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor struct PaletteLibraryTests {
    /// Not those of the app, which are the user's.
    private let defaults = TemporaryDefaults()

    private var library: PaletteLibrary { PaletteLibrary(defaults: defaults) }
    private let dusk = FractalPalette.all[0]

    /// A library with two palettes, and both as they were when added.
    private func libraryOfTwo() -> (PaletteLibrary, one: FractalPalette, other: FractalPalette) {
        let library = library
        let one = library.copy(of: dusk, named: "One"), other = library.copy(of: dusk, named: "Other")
        _ = library.apply(.insert(one, at: 0))
        _ = library.apply(.insert(other, at: 1))
        return (library, one, other)
    }

    // MARK: Saving

    @Test func palettesAreThereTheNextTime() {
        let first = library
        #expect(first.custom.isEmpty && first.all == FractalPalette.all)
        let palette = first.copy(of: dusk, named: "Mine")
        #expect(palette.isCustom && palette.stops == dusk.stops && palette.id != dusk.id)
        _ = first.apply(.insert(palette, at: 0))
        _ = first.apply(.recolor(palette.id, [0x000000, 0xFF8000]))
        #expect(library.custom == first.custom)
        #expect(library.custom.map(\.name) == ["Mine"])
        #expect(library.custom.map(\.stops) == [[0x000000, 0xFF8000]])
        _ = first.apply(.remove(palette.id))
        #expect(library.custom.isEmpty)
    }

    @Test func damagedOnesAreSkipped() {
        let good: [String: Any] = ["id": "a", "name": "Good", "colors": [1, 2, 3]]
        defaults.set([
            good, "text", ["id": "b", "name": "No colors"],
            ["id": "c", "name": "One", "colors": [1]],
            ["id": "d", "name": "Nine", "colors": Array(1...9)],
            ["id": "e", "name": "Not a color", "colors": [1, -5]],
            ["id": "f", "name": "Too bright", "colors": [1, 0x1000000]],
            ["id": "g", "name": " ", "colors": [1, 2]],
            // Twice the same, and like one that comes with the app.
            good, ["id": dusk.id, "name": "Fake", "colors": [1, 2]],
        ] as [Any], forKey: PaletteLibrary.key)
        #expect(library.custom.map(\.name) == ["Good"])
        defaults.set("text", forKey: PaletteLibrary.key)
        #expect(library.custom.isEmpty)
    }

    // MARK: Names

    @Test func newOnesGetNamesOfTheirOwn() {
        let library = library
        for name in ["My Palette", "My Palette 2", "My Palette 3"] {
            let palette = library.copy(of: dusk, named: "My Palette")
            #expect(palette.name == name)
            _ = library.apply(.insert(palette, at: 0))
        }
        #expect(library.copy(of: dusk, named: "Dusk").name == "Dusk 2")
    }

    /// They are told apart by more than their names.
    @Test func sameNamesDontMixThemUp() {
        let (library, _, other) = libraryOfTwo()
        _ = library.apply(.rename(other.id, "One"))
        _ = library.apply(.recolor(other.id, [1, 2]))
        #expect(library.custom.map(\.name) == ["One", "One"])
        #expect(library.custom.map(\.stops) == [dusk.stops, [1, 2]])
        #expect(library.custom[0] != library.custom[1])
    }

    // MARK: Changes

    @Test func changesCanBeReversed() throws {
        let (library, one, other) = libraryOfTwo()
        let before = library.custom
        for change in [
            PaletteChange.remove(one.id), .rename(one.id, "New"), .recolor(other.id, [1, 2]),
            .insert(library.copy(of: dusk, named: "Third"), at: 1),
        ] {
            let reverse = try #require(library.apply(change))
            #expect(library.custom != before)
            _ = library.apply(reverse)
            #expect(library.custom == before)
        }
    }

    @Test func impossibleChangesDoNothing() {
        let library = library
        let palette = library.copy(of: dusk, named: "One")
        _ = library.apply(.insert(palette, at: 5))
        let before = library.custom
        for change in [
            PaletteChange.remove("gone"), .rename("gone", "New"), .recolor("gone", [1, 2]),
            .recolor(palette.id, [1]), .recolor(palette.id, Array(1...9)), .rename(palette.id, "  "),
            // Already there, or nothing new.
            .insert(palette, at: 0), .rename(palette.id, "One"), .recolor(palette.id, palette.stops),
            .remove(dusk.id), .rename(dusk.id, "New"),
        ] {
            #expect(library.apply(change) == nil)
        }
        #expect(library.custom == before)
    }

    @Test func addedColorIsBetweenItsNeighbors() {
        let palette = FractalPalette(id: "a", name: "A", stops: [0x000000, 0x804020])
        #expect(palette.stopsWithAnother == [0x000000, 0x804020, 0x402010])
    }

    // MARK: In use

    @Test func paletteInUseFollowsTheLibrary() {
        let (library, one, other) = libraryOfTwo()
        var explorer = FractalExplorer()
        func change(_ change: PaletteChange) {
            let old = library.all
            _ = library.apply(change)
            explorer.updatePalette(from: old, to: library.all)
        }
        change(.recolor(one.id, [1, 2]))
        #expect(explorer.palette == dusk)
        explorer.palette = other
        change(.recolor(other.id, [3, 4]))
        #expect(explorer.palette.stops == [3, 4])
        // Then the one before it.
        change(.remove(other.id))
        #expect(explorer.palette == library.custom[0])
        change(.remove(one.id))
        #expect(explorer.palette == FractalPalette.all.last)
    }

    /// Those of the menu, also for palettes that come with the app.
    @Test func menuActionsCanBeUndone() {
        let library = library, undoManager = UndoManager()
        var explorer = FractalExplorer(), revealCount = 0
        let actions = PaletteActions(
            library: library, explorer: Binding { explorer } set: { explorer = $0 },
            undoManager: { undoManager }, onReveal: { revealCount += 1 }
        )
        let reef = FractalPalette.all[4]
        for (name, count) in [("Reef Copy", 1), ("Reef Copy 2", 2)] {
            actions.duplicate(reef)
            #expect(explorer.palette.name == name && explorer.palette.stops == reef.stops)
            #expect(library.custom.count == count && explorer.editedPaletteID == nil)
        }
        #expect(undoManager.undoActionName == "Duplicate Palette")
        undoManager.undo()
        #expect(explorer.palette.name == "Reef Copy" && library.custom.map(\.name) == ["Reef Copy"])
        undoManager.undo()
        #expect(explorer.palette == FractalPalette.all[0] && library.custom.isEmpty)
        undoManager.redo()
        #expect(library.custom == [explorer.palette] && revealCount == 3)

        // Changed as well, not only used.
        explorer.palette = reef
        actions.edit(library.custom[0])
        #expect(explorer.palette == library.custom[0])
        #expect(explorer.editedPaletteID == library.custom[0].id)
        // Another one than that in use.
        explorer.palette = reef
        actions.delete(library.custom[0])
        #expect(explorer.palette == reef && library.custom.isEmpty)
        undoManager.undo()
        #expect(explorer.palette == reef && library.custom.count == 1)
    }

    /// The colors can be seen, whichever page of the sidebar was open.
    @Test func changesOpenThePageWithTheColors() {
        let library = library, undoManager = UndoManager()
        var explorer = FractalExplorer()
        let actions = PaletteActions(
            library: library, explorer: Binding { explorer } set: { explorer = $0 },
            undoManager: { undoManager }, onReveal: {}
        )
        for step in [
            { actions.add() }, { actions.edit(library.custom[0]) }, undoManager.undo, undoManager.redo
        ] {
            explorer.sidebarPage = .formula
            step()
            #expect(explorer.sidebarPage == .style)
        }
    }

    /// Typing a name would calculate the picture again.
    @Test func namesDontChangeThePicture() {
        func request(_ palette: FractalPalette) -> FractalRequest {
            FractalRequest(.mandelbrot, size: CGSize(width: 10, height: 10), steps: 10, palette: palette)
        }
        let one = FractalPalette(id: "a", name: "A", stops: [1, 2])
        let renamed = FractalPalette(id: "a", name: "B", stops: [1, 2])
        let recolored = FractalPalette(id: "a", name: "A", stops: [1, 3])
        #expect(request(one).looksLike(request(renamed)))
        #expect(!request(one).looksLike(request(recolored)))
    }
}
