//
//  FunctionListChange.swift
//  PlumaPlot
//

import Foundation

/// A change to the rows of the sidebar that can be undone.
///
/// Undoing reverses only the change itself, rather than putting back a copy of the list. That would
/// drop what was typed in other rows since.
enum FunctionListChange {
    case insert([PlottedFunction], at: Int)
    /// Rows next to each other.
    case remove([PlottedFunction.ID])
    /// To the place of another row, or to the end.
    case move(PlottedFunction.ID, before: PlottedFunction.ID?)
    case setVisible(PlottedFunction.ID, Bool)
    case setTyping(PlottedFunction.ID, PlottedFunction.Typing)
    case setStyle(PlottedFunction.ID, CurveStyle)

    /// A row it changes, unless it removes it.
    var changedID: PlottedFunction.ID? {
        switch self {
        case .insert(let functions, _): functions.first?.id
        case .remove: nil
        case .move(let id, _), .setVisible(let id, _), .setTyping(let id, _), .setStyle(let id, _):
            id
        }
    }
}

extension [PlottedFunction] {
    /// Returns the change that reverses this one, or nil if there is nothing to change.
    mutating func apply(_ change: FunctionListChange) -> FunctionListChange? {
        defer { updateSliderValues() }
        switch change {
        case .insert(let functions, let index):
            insert(contentsOf: functions, at: Swift.min(index, count))
            return .remove(functions.map(\.id))

        case .remove(let ids):
            guard let index = firstIndex(where: { ids.contains($0.id) }) else { return nil }
            let removed = filter { ids.contains($0.id) }
            removeAll { ids.contains($0.id) }
            return .insert(removed, at: index)

        case .move(let id, let nextID):
            guard let index = firstIndex(where: { $0.id == id }) else { return nil }
            let oldNextID = index + 1 < count ? self[index + 1].id : nil
            guard nextID != id, nextID != oldNextID else { return nil }
            let function = remove(at: index)
            insert(function, at: firstIndex { $0.id == nextID } ?? count)
            return .move(id, before: oldNextID)

        case .setVisible(let id, let isVisible):
            guard let index = firstIndex(where: { $0.id == id }) else { return nil }
            defer { self[index].isVisible = isVisible }
            return .setVisible(id, self[index].isVisible)

        case .setTyping(let id, let typing):
            guard let index = firstIndex(where: { $0.id == id }) else { return nil }
            defer { self[index].typing = typing }
            return .setTyping(id, self[index].typing)

        case .setStyle(let id, let style):
            guard let index = firstIndex(where: { $0.id == id }) else { return nil }
            defer { self[index].style = style }
            return .setStyle(id, self[index].style)
        }
    }

    /// Adds the sliders a function needs below it. Nil if it needs none.
    func addingMissingSliders(for id: PlottedFunction.ID) -> FunctionListChange? {
        guard let index = firstIndex(where: { $0.id == id }), !self[index].missingSliders.isEmpty
        else { return nil }
        let sliders = self[index].missingSliders.map { name in
            var slider = PlottedFunction.next(after: self, for: self[index].dimensions)
            slider.text = "\(name) = 1"
            return slider
        }
        return .insert(sliders, at: index + 1)
    }
}
