//
//  SidebarCommands.swift
//  PlumaPlot
//

import SwiftUI

/// What the menus can do with the sidebar.
enum SidebarCommand {
    case addEquation, addTable, addText
    case toggleKeyboard
    /// These are for the row being edited, or the one with the context menu.
    case toggleVisibility, chooseStyle, moveUp, moveDown, remove
    case addSliders, showPoints
}

/// What applies to a row.
struct RowState: Equatable {
    let isDrawable: Bool
    let isVisible: Bool
    let isFirst: Bool
    let isLast: Bool
    /// Whether it has letters without a value.
    let canAddSliders: Bool
    /// Whether it has points to move the graph to.
    let hasPoints: Bool
}

/// The sidebar of a window, for the menu bar.
struct SidebarCommandTarget: Equatable {
    /// The row being edited.
    let row: RowState?
    let isKeyboardPresented: Bool
    @IgnoredWhenComparing var perform: (SidebarCommand) -> Void
}

extension FocusedValues {
    /// Missing without a sidebar, or while it is for fractals.
    @Entry var sidebarCommandTarget: SidebarCommandTarget?
}

/// The context menu of a row. Only has what applies to it.
struct RowMenu: View {
    let row: RowState
    let perform: (SidebarCommand) -> Void

    var body: some View {
        if row.isDrawable {
            Button(
                row.isVisible ? "Hide on Graph" : "Show on Graph",
                systemImage: row.isVisible ? "eye.slash" : "eye"
            ) { perform(.toggleVisibility) }
            Button("Color and Line…", systemImage: "paintpalette") { perform(.chooseStyle) }
            Divider()
        }
        if !row.isFirst {
            Button("Move Up", systemImage: "arrow.up") { perform(.moveUp) }
        }
        if !row.isLast {
            Button("Move Down", systemImage: "arrow.down") { perform(.moveDown) }
        }
        Divider()
        Button("Remove", systemImage: "trash") { perform(.remove) }
    }
}
