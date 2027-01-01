//
//  PaletteActions.swift
//  PlumaPlot
//

import SwiftUI

/// Changes one's own palettes, and which one a window uses, in ways that can be undone there.
struct PaletteActions {
    let library: PaletteLibrary
    @Binding var explorer: FractalExplorer
    /// That of the window, which isn't there yet when the sidebar is first laid out.
    var undoManager: () -> UndoManager?
    /// Brings the colors into view, as something about them was undone or redone.
    let onReveal: () -> Void

    // MARK: Actions

    /// Makes one from that in use, which is a better start than none, and goes on to change it.
    func add() {
        let palette = library.copy(of: explorer.palette, named: "My Palette")
        perform(.insert(palette, at: library.custom.count), using: palette.id, named: "New Palette")
        explorer.sidebarPage = .style
        explorer.editedPaletteID = palette.id
    }

    func duplicate(_ palette: FractalPalette) {
        let copy = library.copy(of: palette, named: "\(palette.name) Copy")
        perform(.insert(copy, at: library.custom.count), using: copy.id, named: "Duplicate Palette")
    }

    /// Uses it as well, to see the changes in the picture.
    func edit(_ palette: FractalPalette) {
        explorer.palette = palette
        explorer.sidebarPage = .style
        explorer.editedPaletteID = palette.id
    }

    func delete(_ palette: FractalPalette) {
        perform(.remove(palette.id), named: "Delete Palette")
    }

    // MARK: Undoing

    /// - Parameter id: The palette to use afterwards. If missing, it stays the same one, or the one before
    ///   it if it is gone.
    func perform(_ change: PaletteChange, using id: FractalPalette.ID? = nil, named name: String) {
        let oldID = explorer.palette.id
        guard let reverse = apply(change) else { return }
        if let id, let palette = library.all.first(where: { $0.id == id }) { explorer.palette = palette }
        registerUndo(reverse, using: explorer.palette.id == oldID ? nil : oldID, named: name)
    }

    /// Without a way to undo it. Returns the change that reverses it, if there was something to change.
    @discardableResult func apply(_ change: PaletteChange) -> PaletteChange? {
        let old = library.all
        let reverse = library.apply(change)
        explorer.updatePalette(from: old, to: library.all)
        return reverse
    }

    /// Undoing it can be redone in turn.
    func registerUndo(
        _ change: PaletteChange, using id: FractalPalette.ID? = nil, named name: String
    ) {
        guard let undoManager = undoManager() else { return }
        var actions = self
        actions.undoManager = undoManager.weakReference
        undoManager.registerStep(named: name, withTarget: library) { [actions] _ in
            actions.explorer.sidebarPage = .style
            actions.perform(change, using: id, named: name)
            actions.onReveal()
        }
    }
}
