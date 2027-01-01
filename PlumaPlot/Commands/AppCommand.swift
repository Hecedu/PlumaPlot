//
//  AppCommand.swift
//  PlumaPlot
//

import Foundation

/// The app's own commands in the menu bar. Each can have a keyboard shortcut, which `ShortcutStore` knows.
/// The names of the cases are in the settings, so they stay.
nonisolated enum AppCommand: String, CaseIterable, Identifiable {
    case newTab, export
    case search, findValue, findMaximum, findMinimum, findIntercept, findIntersection
    case showGraph, showSpace, showFractal
    case zoomIn, zoomOut, resetView
    case toggleGrid, toggleKeyboard, toggleNaturalInput, toggleSidebar
    case addEquation, addTable, addText
    case addSliders, showPoints, toggleVisibility, chooseStyle, moveUp, moveDown, removeRow
    case viewAngled, viewFromAbove, viewFromFront, viewFromSide
    case turnLeft, turnRight, turnUp, turnDown
    case toggleOrthographic, toggleSurfaceGrid, toggleWalls, toggleTracing
    case swapSets, toggleSmallPicture, rotateLeft, rotateRight
    case savePlace, saveJuliaSet, newFormula, editFormula, newPalette, editPalette
    case showShortcuts

    var id: Self { self }

    /// In the order of the menu bar.
    enum Menu: CaseIterable, Identifiable {
        case file, edit, view, function, space, fractal, help

        var id: Self { self }

        var title: String {
            switch self {
            case .file: "File"
            case .edit: "Edit"
            case .view: "View"
            case .function: "Function"
            case .space: "3D"
            case .fractal: "Fractal"
            case .help: "Help"
            }
        }

        /// In the order of the menu.
        var commands: [AppCommand] { AppCommand.allCases.filter { $0.menu == self } }
    }

    var menu: Menu {
        switch self {
        case .newTab, .export: .file
        case .search, .findValue, .findMaximum, .findMinimum, .findIntercept, .findIntersection: .edit
        case .showGraph, .showSpace, .showFractal, .zoomIn, .zoomOut, .resetView, .toggleGrid, .toggleKeyboard,
             .toggleNaturalInput, .toggleSidebar: .view
        case .addEquation, .addTable, .addText, .addSliders, .showPoints, .toggleVisibility, .chooseStyle,
             .moveUp, .moveDown, .removeRow: .function
        case .viewAngled, .viewFromAbove, .viewFromFront, .viewFromSide, .turnLeft, .turnRight, .turnUp,
             .turnDown, .toggleOrthographic, .toggleSurfaceGrid, .toggleWalls, .toggleTracing: .space
        case .swapSets, .toggleSmallPicture, .rotateLeft, .rotateRight, .savePlace, .saveJuliaSet, .newFormula,
             .editFormula, .newPalette, .editPalette: .fractal
        case .showShortcuts: .help
        }
    }

    /// Says what it does without the menu around it. Some menu items say what is next, such as Hide Grid.
    var title: String {
        switch self {
        case .newTab: "New Tab"
        case .export: "Export…"
        case .search: "Show or Hide Search"
        case .findValue: "Find Value"
        case .findMaximum: "Find Maximum"
        case .findMinimum: "Find Minimum"
        case .findIntercept: "Find Y or Z Intercept"
        case .findIntersection: "Find Intersection"
        case .showGraph: AppMode.graph.title
        case .showSpace: AppMode.space.title
        case .showFractal: AppMode.fractal.title
        case .zoomIn: "Zoom In"
        case .zoomOut: "Zoom Out"
        case .resetView: "Reset View"
        case .toggleGrid: "Show or Hide Grid"
        case .toggleKeyboard: "Show or Hide Math Keyboard"
        case .toggleNaturalInput: "Natural Input"
        case .toggleSidebar: "Show or Hide Sidebar"
        case .addEquation: "Add Equation"
        case .addTable: "Add Table"
        case .addText: "Add Text"
        case .addSliders: "Add Sliders"
        case .showPoints: "Show All Points"
        case .toggleVisibility: "Show or Hide on Graph"
        case .chooseStyle: "Color and Line…"
        case .moveUp: "Move Up"
        case .moveDown: "Move Down"
        case .removeRow: "Remove"
        case .viewAngled: "Angled"
        case .viewFromAbove: "From Above"
        case .viewFromFront: "From the Front"
        case .viewFromSide: "From the Side"
        case .turnLeft: "Turn Left"
        case .turnRight: "Turn Right"
        case .turnUp: "Turn Up"
        case .turnDown: "Turn Down"
        case .toggleOrthographic: "Orthographic"
        case .toggleSurfaceGrid: "Surface Grid"
        case .toggleWalls: "Walls at Jumps"
        case .toggleTracing: "Trace Surfaces"
        case .swapSets: "Swap Large and Small Set"
        case .toggleSmallPicture: "Show or Hide Small Picture"
        case .rotateLeft: "Rotate Left"
        case .rotateRight: "Rotate Right"
        case .savePlace: "Save Place"
        case .saveJuliaSet: "Save Julia Set"
        case .newFormula: "New Formula"
        case .editFormula: "Edit Formula"
        case .newPalette: "New Palette"
        case .editPalette: "Edit Palette"
        case .showShortcuts: "Keyboard Shortcuts"
        }
    }

    /// Only for what is done again and again. The others can be given one.
    var standardShortcut: KeyShortcut? {
        switch self {
        case .newTab: KeyShortcut("t", .command)
        case .export: KeyShortcut("e", [.shift, .command])
        case .search: KeyShortcut("f", .command)
        case .showGraph: KeyShortcut("1", .command)
        case .showSpace: KeyShortcut("2", .command)
        case .showFractal: KeyShortcut("3", .command)
        case .zoomIn: KeyShortcut("=", .command)
        case .zoomOut: KeyShortcut("-", .command)
        // Quick to reach, and still types a letter in a field.
        case .resetView: KeyShortcut("f")
        case .toggleGrid: KeyShortcut("'", .command)
        case .toggleKeyboard: KeyShortcut("k", .command)
        case .toggleSidebar: KeyShortcut("s", [.control, .command])
        case .addEquation: KeyShortcut("n", [.shift, .command])
        case .toggleVisibility: KeyShortcut("h", [.shift, .command])
        case .chooseStyle: KeyShortcut("c", [.shift, .command])
        case .moveUp: KeyShortcut(KeyShortcut.upArrow, [.control, .command])
        case .moveDown: KeyShortcut(KeyShortcut.downArrow, [.control, .command])
        // Without Shift, it deletes text in the row.
        case .removeRow: KeyShortcut(KeyShortcut.delete, [.shift, .command])
        case .turnLeft: KeyShortcut(KeyShortcut.leftArrow, [.option, .command])
        case .turnRight: KeyShortcut(KeyShortcut.rightArrow, [.option, .command])
        case .turnUp: KeyShortcut(KeyShortcut.upArrow, [.option, .command])
        case .turnDown: KeyShortcut(KeyShortcut.downArrow, [.option, .command])
        case .swapSets: KeyShortcut("j", .command)
        case .rotateLeft: KeyShortcut("l", .command)
        case .rotateRight: KeyShortcut("r", .command)
        case .savePlace: KeyShortcut("d", .command)
        case .saveJuliaSet: KeyShortcut("d", [.shift, .command])
        // Next to that of the Help menu, which the item is in.
        case .showShortcuts: KeyShortcut("/", .command)
        default: nil
        }
    }

    /// Works as well, for those who are used to it, as long as the command has its usual shortcut. A menu item
    /// can only have one, so a button in the window takes it.
    var secondShortcut: KeyShortcut? {
        switch self {
        case .resetView: KeyShortcut("0", .command)
        case .zoomIn: KeyShortcut("+", .command)
        default: nil
        }
    }
}
