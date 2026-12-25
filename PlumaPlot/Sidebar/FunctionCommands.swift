//
//  FunctionCommands.swift
//  PlumaPlot
//

import SwiftUI

/// What the menus can do with the sidebar.
enum SidebarCommand {
    case addEquation, addTable, addText
    case toggleKeyboard
    /// These are for the row being edited, or the one with the context menu.
    case toggleVisibility, chooseStyle, moveUp, moveDown, remove
}

/// What applies to a row.
struct RowState: Equatable {
    let isDrawable: Bool
    let isVisible: Bool
    let isFirst: Bool
    let isLast: Bool
}

/// The sidebar of a window, for the menu bar.
struct SidebarCommands: Equatable {
    /// The row being edited.
    let row: RowState?
    let isKeyboardPresented: Bool
    let perform: (SidebarCommand) -> Void

    /// Always performs the same way, so the menus only change along with the rest.
    static func == (a: Self, b: Self) -> Bool {
        a.row == b.row && a.isKeyboardPresented == b.isKeyboardPresented
    }
}

extension FocusedValues {
    /// Missing without a sidebar, or while it is for fractals.
    @Entry var sidebarCommands: SidebarCommands?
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

/// The menu bar's commands for the sidebar of the window in front. Always has all of them.
struct FunctionCommands: Commands {
    @FocusedValue(\.sidebarCommands) private var sidebar

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            button(
                sidebar?.isKeyboardPresented == true ? "Hide Math Keyboard" : "Show Math Keyboard",
                .toggleKeyboard
            )
            Divider()
        }
        CommandMenu("Function") {
            button("Add Equation", .addEquation)
            button("Add Table", .addTable)
            button("Add Text", .addText)
            Divider()
            Group {
                Group {
                    button(
                        row?.isVisible == false ? "Show on Graph" : "Hide on Graph",
                        .toggleVisibility
                    )
                    button("Color and Line…", .chooseStyle)
                }
                .disabled(row?.isDrawable != true)
                Divider()
                button("Move Up", .moveUp)
                    .keyboardShortcut(.upArrow, modifiers: [.control, .command])
                    .disabled(row?.isFirst == true)
                button("Move Down", .moveDown)
                    .keyboardShortcut(.downArrow, modifiers: [.control, .command])
                    .disabled(row?.isLast == true)
                Divider()
                button("Remove", .remove)
            }
            .disabled(row == nil)
        }
    }

    private var row: RowState? { sidebar?.row }

    private func button(_ title: String, _ command: SidebarCommand) -> some View {
        Button(title) { sidebar?.perform(command) }
            .disabled(sidebar == nil)
    }
}
