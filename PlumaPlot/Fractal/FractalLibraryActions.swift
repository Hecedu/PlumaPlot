//
//  FractalLibraryActions.swift
//  PlumaPlot
//

import SwiftUI

/// Saves formulas, places and Julia sets, and changes or deletes them, in ways that can be undone in the
/// window.
struct FractalLibraryActions {
    let library: FractalLibrary
    @Binding var explorer: FractalExplorer
    let largePictureSize: CGSize
    /// That of the window, which isn't there yet when the sidebar is first laid out.
    var undoManager: () -> UndoManager?
    /// Brings the sidebar into view, as something in it was undone or redone.
    let onReveal: () -> Void

    // MARK: Saving

    /// Whether the formula is there to save something in. One that came with a file has to be added first.
    var isFormulaKept: Bool { library.hasFormula(explorer.formula.id) }

    // Those in the galleries of the formula that is shown.
    var places: [FractalPlace] { explorer.formula.places + library.places(in: explorer.formula) }
    var juliaSets: [FractalPlace] {
        explorer.formula.juliaPlaces + library.juliaSets(of: explorer.formula)
    }
    /// Only one's own, as the others are looked for.
    var juliaPlaces: [FractalPlace] { library.juliaPlaces(in: explorer.formula, c: explorer.c) }

    /// Makes one from that in use, which is a better start than none, and goes on to change it. One that
    /// came with a file is added as it is.
    func addFormula() {
        let shown = explorer.formula, oldID = shown.id
        let added = (isFormulaKept ? nil : shown.saved) ?? SavedFormula(
            id: UUID().uuidString,
            name: "My Formula".madeUnique(among: library.formulas.map(\.name)), text: shown.text,
            start: shown.startText, point: explorer.c
        )
        guard let reverse = library.apply(.insert(
            formulas: [(library.formulas.count, added)], places: []
        )), let copy = library.fractalFormulas.last else { return }
        explorer.adopt(copy, in: largePictureSize)
        explorer.sidebarPage = .formula
        explorer.formulaTab = .sets
        explorer.isFormulaEdited = true
        registerUndo(reverse, opening: copy.id == oldID ? nil : oldID, named: "New Formula")
    }

    /// Whether the large picture is a part of the formula's set that isn't in the gallery yet.
    var canSavePlace: Bool {
        isFormulaKept && !explorer.isJuliaLarge
            && !places.contains { explorer.isShowing($0, in: largePictureSize) }
    }

    /// Returns what was saved, to name it.
    func savePlace() -> SavedPlace.ID? {
        guard canSavePlace else { return nil }
        let place = place(
            "My Place", besides: places, c: nil, part: explorer.capturePart(in: largePictureSize)
        )
        return save([place], named: "Save Place")
    }

    var canSaveJuliaSet: Bool {
        isFormulaKept && !juliaSets.contains(where: explorer.isUsingJuliaSet)
    }

    func saveJuliaSet() -> SavedPlace.ID? {
        guard canSaveJuliaSet else { return nil }
        return save([juliaSet], named: "Save Julia Set")
    }

    private var juliaSet: SavedPlace {
        place("My Julia Set", besides: juliaSets, c: explorer.c, part: nil)
    }

    /// Whether the large picture is a part of the Julia set that isn't saved yet. It can be one that was
    /// found, as those have no names.
    var canSaveJuliaPlace: Bool {
        isFormulaKept && explorer.isJuliaLarge && !([.whole(explorer.juliaSet)] + juliaPlaces)
            .contains { explorer.isShowing($0, in: largePictureSize) }
    }

    /// Saves its Julia set as well if it isn't in the gallery, as it would be hard to find again.
    func saveJuliaPlace() -> SavedPlace.ID? {
        guard canSaveJuliaPlace else { return nil }
        let place = place(
            "My Place", besides: juliaPlaces, c: explorer.c, part: explorer.capturePart(in: largePictureSize)
        )
        return save((canSaveJuliaSet ? [juliaSet] : []) + [place], named: "Save Place")
    }

    /// Whether there is a part of either set to save.
    var canSaveShownPlace: Bool { explorer.isJuliaLarge ? canSaveJuliaPlace : canSavePlace }

    /// The part of the large set in view. Shows it in its gallery, to be named there.
    func saveShownPlace() {
        guard canSaveShownPlace else { return }
        explorer.isFormulaEdited = false
        if explorer.isJuliaLarge {
            explorer.sidebarPage = .juliaSet
            explorer.juliaTab = .places
            explorer.placeToNameID = saveJuliaPlace()
        } else {
            explorer.sidebarPage = .formula
            explorer.formulaTab = .places
            explorer.placeToNameID = savePlace()
        }
    }

    /// The same for the Julia set, large or small.
    func saveShownJuliaSet() {
        guard canSaveJuliaSet else { return }
        explorer.isFormulaEdited = false
        explorer.sidebarPage = .juliaSet
        explorer.juliaTab = .sets
        explorer.placeToNameID = saveJuliaSet()
    }

    private func place(
        _ name: String, besides others: [FractalPlace], c: Complex?, part: FractalPlace.Part?
    ) -> SavedPlace {
        SavedPlace(
            id: UUID().uuidString, name: name.madeUnique(among: others.map(\.name)),
            formulaID: explorer.formula.id, c: c, part: part
        )
    }

    /// Returns the last one.
    private func save(_ places: [SavedPlace], named name: String) -> SavedPlace.ID? {
        let count = library.places.count
        perform(
            .insert(formulas: [], places: places.enumerated().map { (count + $0, $1) }), named: name
        )
        return places.last?.id
    }

    // MARK: Changing

    /// Shows its fields, and the formula as well, to see the changes in the picture.
    func edit(_ id: SavedFormula.ID) {
        if explorer.formula.id != .saved(id) { open(.saved(id)) }
        explorer.sidebarPage = .formula
        explorer.isFormulaEdited = true
    }

    func deleteFormula(_ id: SavedFormula.ID) {
        explorer.dropFileFormula(.saved(id))
        perform(.remove([id]), named: "Delete Formula")
    }

    func deletePlace(_ id: SavedPlace.ID) {
        guard let place = library.savedPlace(id) else { return }
        perform(.remove([id]), named: "Delete \(place.kind)")
    }

    func open(_ id: FractalFormula.ID) {
        let formulas = FractalFormula.famous + library.fractalFormulas + explorer.fileFormulas
        if let formula = formulas.first(where: { $0.id == id }) { explorer.open(formula) }
    }

    // MARK: Undoing

    /// - Parameter id: The formula to go on with if the one in use is gone, or is there again.
    private func perform(
        _ change: FractalLibraryChange, opening id: FractalFormula.ID? = nil, named name: String
    ) {
        let oldID = explorer.formula.id
        guard let reverse = apply(change) else { return }
        let isGone = explorer.formula.id != oldID
        if let id, id != explorer.formula.id {
            if case .insert = change { open(id) } else if isGone { open(id) }
        }
        registerUndo(reverse, opening: explorer.formula.id == oldID ? nil : oldID, named: name)
    }

    /// Without a way to undo it. Returns the change that reverses it, if there was something to change.
    @discardableResult func apply(_ change: FractalLibraryChange) -> FractalLibraryChange? {
        let reverse = library.apply(change)
        explorer.updateFormulas(from: library.fractalFormulas)
        return reverse
    }

    /// Undoing it can be redone in turn.
    func registerUndo(
        _ change: FractalLibraryChange, opening id: FractalFormula.ID? = nil, named name: String
    ) {
        guard let undoManager = undoManager() else { return }
        var actions = self
        actions.undoManager = undoManager.weakReference
        undoManager.registerStep(named: name, withTarget: library) { [actions] _ in
            actions.showGallery(for: change)
            actions.perform(change, opening: id, named: name)
            actions.onReveal()
        }
    }

    /// Where the change can be seen.
    private func showGallery(for change: FractalLibraryChange) {
        let hasFormula: Bool, places: [SavedPlace]
        switch change {
        case .insert(let newFormulas, let newPlaces):
            (hasFormula, places) = (!newFormulas.isEmpty, newPlaces.map(\.place))
        case .remove(let ids):
            hasFormula = library.formulas.contains { ids.contains($0.id) }
            places = library.places.filter { ids.contains($0.id) }
        case .updateFormula:
            (hasFormula, places) = (true, [])
        case .renamePlace(let id, _):
            (hasFormula, places) = (false, library.places.filter { $0.id == id })
        }
        if hasFormula {
            explorer.sidebarPage = .formula
            explorer.formulaTab = .sets
        } else if let place = places.last {
            if place.c == nil {
                explorer.sidebarPage = .formula
                explorer.formulaTab = .places
            } else {
                explorer.sidebarPage = .juliaSet
                explorer.juliaTab = place.isJuliaSet ? .sets : .places
            }
        }
    }
}
