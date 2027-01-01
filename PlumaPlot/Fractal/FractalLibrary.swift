//
//  FractalLibrary.swift
//  PlumaPlot
//

import Foundation

/// A formula that was typed, to go back to.
nonisolated struct SavedFormula: Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var text: String
    /// Where z starts, the way it was typed.
    var start: String
    /// The point c when it was saved.
    let point: Complex
}

/// Somewhere to go back to: a part of a formula's set, a Julia set, or a part of one.
nonisolated struct SavedPlace: Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    let formulaID: FractalFormula.ID
    /// Of the Julia set. Missing for the set of all c.
    let c: Complex?
    /// Missing for all of a Julia set.
    let part: FractalPlace.Part?

    var isJuliaSet: Bool { c != nil && part == nil }
    /// For buttons and the names of changes.
    var kind: String { isJuliaSet ? "Julia Set" : "Place" }

    func isInside(_ other: SavedPlace) -> Bool {
        other.isJuliaSet && part != nil && c == other.c && formulaID == other.formulaID
    }
}

/// A change to what was saved that can be undone.
nonisolated enum FractalLibraryChange {
    /// With where they go, from first to last.
    case insert(
        formulas: [(index: Int, formula: SavedFormula)], places: [(index: Int, place: SavedPlace)]
    )
    /// Formulas and places, along with the places in them.
    case remove(Set<String>)
    case updateFormula(SavedFormula)
    case renamePlace(SavedPlace.ID, String)
}

/// One's own formulas, places and Julia sets. All windows share them, and they are saved with each change.
@Observable final class FractalLibrary {
    static let shared = FractalLibrary(defaults: .app)
    nonisolated static let formulasKey = "CustomFormulas"
    nonisolated static let placesKey = "CustomPlaces"

    /// Oldest first, like the places.
    private(set) var formulas: [SavedFormula]
    private(set) var places: [SavedPlace]
    /// The same as `formulas`, to explore.
    private(set) var fractalFormulas: [FractalFormula]
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        var ids: Set<String> = []
        let formulas = (defaults.array(forKey: Self.formulasKey) ?? []).compactMap(SavedFormula.init)
            .filter { (try? FractalFormula.saved($0)) != nil && ids.insert($0.id).inserted }
        self.formulas = formulas
        fractalFormulas = formulas.compactMap { try? .saved($0) }
        // All of it has to be there before `hasFormula` can be used.
        places = []
        places = (defaults.array(forKey: Self.placesKey) ?? []).compactMap(SavedPlace.init).filter {
            hasFormula($0.formulaID) && ids.insert($0.id).inserted
        }
    }

    // MARK: Formulas

    /// Missing if it isn't one of one's own.
    func savedFormula(_ id: FractalFormula.ID) -> SavedFormula? { formulas.first { .saved($0.id) == id } }

    /// Whether it is there to save something in. Those that come with the app always are.
    func hasFormula(_ id: FractalFormula.ID) -> Bool {
        if case .saved = id { savedFormula(id) != nil } else { true }
    }

    // MARK: Places

    func savedPlace(_ id: SavedPlace.ID?) -> SavedPlace? { places.first { $0.id == id } }

    /// In the formula's set of all c.
    func places(in formula: FractalFormula) -> [FractalPlace] {
        fractalPlaces(of: formula) { $0.c == nil }
    }

    func juliaSets(of formula: FractalFormula) -> [FractalPlace] {
        fractalPlaces(of: formula, where: \.isJuliaSet)
    }

    func juliaPlaces(in formula: FractalFormula, c: Complex) -> [FractalPlace] {
        fractalPlaces(of: formula) { $0.c == c && $0.part != nil }
    }

    private func fractalPlaces(
        of formula: FractalFormula, where isIncluded: (SavedPlace) -> Bool
    ) -> [FractalPlace] {
        places.filter { $0.formulaID == formula.id && isIncluded($0) }.map { place in
            FractalPlace(
                name: place.name, set: FractalSet(rule: formula.rule, c: place.c), part: place.part,
                savedID: place.id
            )
        }
    }

    // MARK: Changes

    /// Returns the change that reverses this one, or nil if there is nothing to change.
    func apply(_ change: FractalLibraryChange) -> FractalLibraryChange? {
        switch change {
        case .insert(let newFormulas, let newPlaces):
            var ids: Set<String> = []
            for (index, formula) in newFormulas
            where !formulas.contains(where: { $0.id == formula.id }) {
                formulas.insert(formula, at: min(index, formulas.count))
                ids.insert(formula.id)
            }
            for (index, place) in newPlaces
            // Its formula can be gone by now, deleted in another window.
            where !places.contains(where: { $0.id == place.id }) && hasFormula(place.formulaID) {
                places.insert(place, at: min(index, places.count))
                ids.insert(place.id)
            }
            guard !ids.isEmpty else { return nil }
            save()
            return .remove(ids)

        case .remove(let ids):
            let sets = places.filter { ids.contains($0.id) }
            let oldFormulas = formulas.enumerated().filter { ids.contains($1.id) }
            let oldPlaces = places.enumerated().filter { _, place in
                if case .saved(let id) = place.formulaID, ids.contains(id) { return true }
                return ids.contains(place.id) || sets.contains(where: place.isInside)
            }
            guard !oldFormulas.isEmpty || !oldPlaces.isEmpty else { return nil }
            formulas.removeAll { ids.contains($0.id) }
            places.removeAll { place in oldPlaces.contains { $1.id == place.id } }
            save()
            return .insert(formulas: oldFormulas.map { ($0, $1) }, places: oldPlaces.map { ($0, $1) })

        case .updateFormula(let formula):
            guard let index = formulas.firstIndex(where: { $0.id == formula.id }),
                  formulas[index] != formula, !formula.name.isBlankName,
                  (try? FractalFormula.saved(formula)) != nil else { return nil }
            let old = formulas[index]
            formulas[index] = formula
            save()
            return .updateFormula(old)

        case .renamePlace(let id, let name):
            guard let index = places.firstIndex(where: { $0.id == id }), places[index].name != name,
                  !name.isBlankName else { return nil }
            let old = places[index].name
            places[index].name = name
            save()
            return .renamePlace(id, old)
        }
    }

    private func save() {
        fractalFormulas = formulas.compactMap { try? .saved($0) }
        defaults.set(formulas.map(\.propertyList), forKey: Self.formulasKey)
        defaults.set(places.map(\.propertyList), forKey: Self.placesKey)
    }
}

// MARK: Saving

nonisolated extension FractalFormula.ID {
    /// Never changes, as it is in what was saved. Those of saved formulas are random.
    private static let names: [(id: Self, name: String)] = [
        (.mandelbrot, "mandelbrot"), (.cubic, "cubic"), (.quartic, "quartic"),
        (.burningShip, "burningShip"), (.tricorn, "tricorn"), (.newton, "newton"),
    ]

    var savedName: String {
        if case .saved(let id) = self { return id }
        return Self.names.first { $0.id == self }?.name ?? ""
    }

    init(savedName: String) {
        self = Self.names.first { $0.name == savedName }?.id ?? .saved(savedName)
    }
}

nonisolated extension SavedFormula {
    fileprivate var propertyList: [String: Any] {
        ["id": id, "name": name, "text": text, "start": start, "point": point.numbers]
    }

    /// Nil if it can't be read.
    fileprivate init?(propertyList: Any) {
        guard let values = propertyList as? [String: Any], let id = values["id"] as? String,
              let name = values["name"] as? String, !name.isBlankName,
              let text = values["text"] as? String, let start = values["start"] as? String,
              let point = Complex(values["point"] as? [Double]) else { return nil }
        self.init(id: id, name: name, text: text, start: start, point: point)
    }
}

nonisolated extension SavedPlace {
    fileprivate var propertyList: [String: Any] {
        var values: [String: Any] = ["id": id, "name": name, "formula": formulaID.savedName]
        values["c"] = c?.numbers
        values["center"] = part?.center.numbers
        values["width"] = part?.width
        if let angle = part?.angle, angle != 0 { values["angle"] = angle }
        return values
    }

    /// Nil if it can't be read.
    fileprivate init?(propertyList: Any) {
        guard let values = propertyList as? [String: Any], let id = values["id"] as? String,
              let name = values["name"] as? String, !name.isBlankName,
              let formula = values["formula"] as? String else { return nil }
        let c = Complex(values["c"] as? [Double]), center = Complex(values["center"] as? [Double])
        let width = values["width"] as? Double ?? .nan, angle = values["angle"] as? Double ?? 0
        let part = center.flatMap { center in
            width.isFinite && width > 0
                ? FractalPlace.Part(center: center, width: width, angle: angle.isFinite ? angle : 0) : nil
        }
        // A part of it is missing, or all.
        guard (values["c"] == nil) == (c == nil),
              (values["center"] == nil && values["width"] == nil) == (part == nil),
              c != nil || part != nil else { return nil }
        self.init(id: id, name: name, formulaID: FractalFormula.ID(savedName: formula), c: c, part: part)
    }
}
