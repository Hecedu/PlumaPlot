//
//  MenuCommands.swift
//  PlumaPlot
//

import SwiftUI

/// Everything the app adds to the menu bar. All items are always there, and dimmed while they don't apply.
struct MenuCommands: Commands {
    var body: some Commands {
        FileCommands()
        EditCommands()
        ViewCommands()
        FunctionCommands()
        SpaceCommands()
        FractalCommands()
        HelpCommands()
    }
}

/// An item with the shortcut that its command has now.
private struct CommandButton: View {
    let command: AppCommand
    /// Instead of that of the command, to say what is next.
    var title: String?
    var systemImage: String?
    let action: () -> Void

    init(_ command: AppCommand, title: String? = nil, systemImage: String? = nil, action: @escaping () -> Void) {
        self.command = command
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Group {
            if let systemImage {
                Button(title ?? command.title, systemImage: systemImage, action: action)
            } else {
                Button(title ?? command.title, action: action)
            }
        }
        .shortcut(for: command)
    }
}

/// The same with a checkmark while it is on. The menu can be out of date until it opens, so the action finds out
/// by itself what to change.
private struct CommandToggle: View {
    let command: AppCommand
    var title: String?
    let isOn: Bool
    let action: () -> Void

    init(_ command: AppCommand, title: String? = nil, isOn: Bool, action: @escaping () -> Void) {
        self.command = command
        self.title = title
        self.isOn = isOn
        self.action = action
    }

    var body: some View {
        Toggle(title ?? command.title, isOn: Binding { isOn } set: { _ in action() }).shortcut(for: command)
    }
}

// MARK: - File, Edit and View

private struct FileCommands: Commands {
    @FocusedValue(\.windowCommandTarget) private var window

    var body: some Commands {
        CommandGroup(after: .newItem) {
            CommandButton(.newTab) { window?.perform(.newTab) }.disabled(window == nil)
        }
        CommandGroup(after: .importExport) {
            CommandButton(.export, systemImage: "square.and.arrow.up") { window?.perform(.export) }
                .disabled(window?.canExport != true)
        }
    }
}

private struct EditCommands: Commands {
    @FocusedValue(\.windowCommandTarget) private var window

    private var kinds: [(command: AppCommand, title: String, kind: GraphSearch.Kind)] {
        // As in the panel.
        let intercept = GraphSearch.Kind.yIntercept.title(for: window?.mode == .space ? .three : .two)
        return [
            (.findValue, "Value", .value), (.findMaximum, "Maximum", .maximum), (.findMinimum, "Minimum", .minimum),
            (.findIntercept, intercept, .yIntercept), (.findIntersection, "Intersection", .intersection),
        ]
    }

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Menu("Find") {
                Group {
                    CommandButton(.search, title: window?.searchKind == nil ? "Show Search" : "Hide Search") {
                        window?.perform(.toggleSearch)
                    }
                    Divider()
                    ForEach(kinds, id: \.command) { item in
                        CommandToggle(item.command, title: item.title, isOn: window?.searchKind == item.kind) {
                            window?.perform(.find(item.kind))
                        }
                    }
                }
                // The menu itself stays, to see what is in it.
                .disabled(window?.hasFunctions != true)
            }
        }
    }
}

private struct ViewCommands: Commands {
    @FocusedValue(\.windowCommandTarget) private var window
    @FocusedValue(\.sidebarCommandTarget) private var sidebar
    @AppStorage(AppSettings.usesNaturalInput, store: .app) private var usesNaturalInput

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            Group {
                ForEach(AppMode.allCases, id: \.self) { mode in
                    CommandToggle(mode.command, isOn: window?.mode == mode) { window?.perform(.show(mode)) }
                }
                Divider()
                CommandButton(.zoomIn, systemImage: "plus.magnifyingglass") {
                    window?.perform(.zoom(by: ZoomControls.step))
                }
                CommandButton(.zoomOut, systemImage: "minus.magnifyingglass") {
                    window?.perform(.zoom(by: 1 / ZoomControls.step))
                }
                CommandButton(.resetView, systemImage: "scope") { window?.perform(.resetView) }
                Divider()
                CommandButton(.toggleGrid, title: window?.isGridShown == true ? "Hide Grid" : "Show Grid") {
                    window?.perform(.toggleGrid)
                }
                CommandButton(
                    .toggleSidebar, title: window?.isSidebarPresented == true ? "Hide Sidebar" : "Show Sidebar"
                ) { window?.perform(.toggleSidebar) }
            }
            .disabled(window == nil)
            CommandButton(
                .toggleKeyboard,
                title: sidebar?.isKeyboardPresented == true ? "Hide Math Keyboard" : "Show Math Keyboard"
            ) { sidebar?.perform(.toggleKeyboard) }
                .disabled(sidebar == nil)
            Divider()
            // Also for the formulas of fractals, and in all windows.
            CommandToggle(.toggleNaturalInput, isOn: usesNaturalInput) { usesNaturalInput.toggle() }
            Divider()
        }
    }
}

// MARK: - The app's own menus

/// For the row being edited, but for the first items.
private struct FunctionCommands: Commands {
    @FocusedValue(\.windowCommandTarget) private var window
    @FocusedValue(\.sidebarCommandTarget) private var sidebar

    private var row: RowState? { sidebar?.row }

    var body: some Commands {
        CommandMenu(AppCommand.Menu.function.title) {
            Group {
                CommandButton(.addEquation) { add(.addEquation) }
                CommandButton(.addTable) { add(.addTable) }
                CommandButton(.addText) { add(.addText) }
            }
            .disabled(sidebar == nil && window?.hasFunctions != true)
            Divider()
            Group {
                CommandButton(.addSliders) { sidebar?.perform(.addSliders) }
                    .disabled(row?.canAddSliders != true)
                CommandButton(.showPoints) { sidebar?.perform(.showPoints) }
                    .disabled(row?.hasPoints != true)
                Divider()
                Group {
                    CommandButton(
                        .toggleVisibility, title: row?.isVisible == false ? "Show on Graph" : "Hide on Graph"
                    ) { sidebar?.perform(.toggleVisibility) }
                    CommandButton(.chooseStyle) { sidebar?.perform(.chooseStyle) }
                }
                .disabled(row?.isDrawable != true)
                Divider()
                CommandButton(.moveUp) { sidebar?.perform(.moveUp) }.disabled(row?.isFirst == true)
                CommandButton(.moveDown) { sidebar?.perform(.moveDown) }.disabled(row?.isLast == true)
                Divider()
                CommandButton(.removeRow) { sidebar?.perform(.remove) }
            }
            .disabled(row == nil)
        }
    }

    /// A hidden sidebar comes back for it.
    private func add(_ command: SidebarCommand) {
        if let sidebar, window?.isSidebarPresented != false {
            sidebar.perform(command)
        } else {
            window?.perform(.add(command))
        }
    }
}

/// Has everything that can be done with gestures as well.
private struct SpaceCommands: Commands {
    @FocusedValue(\.spaceCommandTarget) private var target

    var body: some Commands {
        CommandMenu(AppCommand.Menu.space.title) {
            Group {
                ForEach(SpaceDirection.choices, id: \.command) { choice in
                    CommandToggle(choice.command, isOn: target?.direction == choice.direction) {
                        let glides = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                        target?.change { $0.look(from: choice.direction, glides: glides) }
                    }
                }
                Divider()
                ForEach(ArrowDirection.allCases, id: \.self) { direction in
                    CommandButton(direction.turnCommand) {
                        target?.change { $0.viewport.direction.turn(direction) }
                    }
                }
                Divider()
                CommandToggle(.toggleOrthographic, isOn: target?.isOrthographic == true) {
                    target?.change { $0.viewport.isOrthographic.toggle() }
                }
                CommandToggle(.toggleSurfaceGrid, isOn: target?.isSurfaceGridShown == true) {
                    target?.change { $0.isSurfaceGridShown.toggle() }
                }
                CommandToggle(.toggleWalls, isOn: target?.hasWalls == true) {
                    target?.change { $0.viewport.hasWalls.toggle() }
                }
                CommandToggle(.toggleTracing, isOn: target?.tracesSurfaces == true) {
                    target?.change { $0.tracesSurfaces.toggle() }
                }
            }
            .disabled(target == nil)
        }
    }
}

private struct FractalCommands: Commands {
    @FocusedValue(\.fractalCommandTarget) private var target

    var body: some Commands {
        CommandMenu(AppCommand.Menu.fractal.title) {
            Group {
                CommandButton(.swapSets, title: "Explore \(target?.smallSetName ?? "Julia Set")") {
                    target?.perform(.swapSets)
                }
                CommandButton(
                    .toggleSmallPicture,
                    title: target?.isSmallPictureHidden == true ? "Show Small Picture" : "Hide Small Picture"
                ) { target?.perform(.toggleSmallPicture) }
                Menu("Small Picture Position") {
                    ForEach(FractalCorner.allCases, id: \.self) { corner in
                        Toggle(corner.title, isOn: Binding { target?.corner == corner } set: { _ in
                            target?.perform(.moveSmallPicture(corner))
                        })
                    }
                }
                Divider()
                ForEach(FractalTurn.allCases, id: \.self) { turn in
                    CommandButton(turn.command, systemImage: turn.systemImage) { target?.perform(.rotate(turn)) }
                }
                Divider()
                CommandButton(.savePlace) { target?.perform(.savePlace) }
                    .disabled(target?.canSavePlace != true)
                CommandButton(.saveJuliaSet) { target?.perform(.saveJuliaSet) }
                    .disabled(target?.canSaveJuliaSet != true)
                Divider()
                CommandButton(.newFormula) { target?.perform(.newFormula) }
                CommandButton(.editFormula) { target?.perform(.editFormula) }
                    .disabled(target?.canEditFormula != true)
                Divider()
                CommandButton(.newPalette) { target?.perform(.newPalette) }
                CommandButton(.editPalette) { target?.perform(.editPalette) }
                    .disabled(target?.canEditPalette != true)
            }
            .disabled(target == nil)
        }
    }
}

// MARK: - Help

private struct HelpCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .help) {
            CommandButton(.showShortcuts) { openWindow(id: ShortcutsHelp.windowID) }
        }
    }
}
