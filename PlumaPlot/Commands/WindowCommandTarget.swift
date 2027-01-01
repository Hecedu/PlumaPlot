//
//  WindowCommandTarget.swift
//  PlumaPlot
//

import SwiftUI

/// What the menu bar can do with the window in front, whatever it shows.
struct WindowCommandTarget: Equatable {
    enum Command {
        case newTab, export
        case show(AppMode)
        case zoom(by: Double)
        case resetView
        case toggleGrid, toggleSidebar, toggleSearch
        case find(GraphSearch.Kind)
        /// While its sidebar isn't there to do it.
        case add(SidebarCommand)
    }

    /// The window it is for.
    let window: ObjectIdentifier
    let mode: AppMode
    let isGridShown: Bool
    let isSidebarPresented: Bool
    /// Missing while the search panel is closed.
    let searchKind: GraphSearch.Kind?
    /// Whether there is something to export, and no export going on.
    let canExport: Bool
    @IgnoredWhenComparing var perform: (Command) -> Void

    var hasFunctions: Bool { mode != .fractal }
}

/// What the menu bar can do with the fractal of the window in front.
struct FractalCommandTarget: Equatable {
    enum Command {
        case swapSets, toggleSmallPicture
        case moveSmallPicture(FractalCorner)
        case rotate(FractalTurn)
        case savePlace, saveJuliaSet
        case newFormula, editFormula, newPalette, editPalette
    }

    let window: ObjectIdentifier
    /// What the small picture has, to explore it instead.
    let smallSetName: String
    let isSmallPictureHidden: Bool
    let corner: FractalCorner
    let canSavePlace: Bool
    let canSaveJuliaSet: Bool
    /// Those that come with the app can't be changed.
    let canEditFormula: Bool
    let canEditPalette: Bool
    @IgnoredWhenComparing var perform: (Command) -> Void
}

/// For an action that always does the same, so that the menus only change along with the rest.
@propertyWrapper struct IgnoredWhenComparing<Value>: Equatable {
    var wrappedValue: Value

    static func == (a: Self, b: Self) -> Bool { true }
}

extension FocusedValues {
    @Entry var windowCommandTarget: WindowCommandTarget?
    /// Missing in the other modes.
    @Entry var fractalCommandTarget: FractalCommandTarget?
}
