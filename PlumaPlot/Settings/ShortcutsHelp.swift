//
//  ShortcutsHelp.swift
//  PlumaPlot
//

import SwiftUI

/// Lists the keyboard shortcuts as they are now, and what the mouse and trackpad can do.
struct ShortcutsHelp: View {
    static let windowID = "KeyboardShortcuts"
    static let title = "Keyboard Shortcuts"

    /// What can be done without the menu bar.
    static let gestures: [(title: String, items: [(name: String, action: String)])] = [
        ("Mouse and Trackpad in Graphs", [
            ("Move the graph", "Drag"),
            ("Trace a curve", "Drag the curve"),
            ("Zoom", "Scroll or pinch"),
        ]),
        ("Mouse and Trackpad in 3D Graphs", [
            ("Turn the graph", "Drag, or twist with two fingers"),
            ("Move the graph", "⇧ and drag"),
            ("Trace a surface", "⌥ and drag the surface"),
            ("Zoom", "Scroll or pinch"),
        ]),
        ("Mouse and Trackpad in Fractals", [
            ("Move the picture", "Drag"),
            ("Zoom", "Scroll or pinch"),
            ("Zoom in and go on", "Double-click and hold"),
            ("Zoom out and go on", "⌥, double-click and hold"),
            ("Rotate", "Twist with two fingers"),
            ("Move the point of the Julia set", "Drag it, or ⌘-click its new place"),
        ]),
        ("In the Sidebar", [
            ("Go to the next row, or add one", "↩"),
            ("Choose color and line", "Right-click the number"),
            ("Move a row", "Drag the number"),
        ]),
        ("In the Export Preview", [
            ("Move the picture", "Drag or arrow keys"),
            ("Move it in larger steps", "⇧ and arrow keys"),
            ("Move it without snapping", "⌘ and drag"),
            ("Turn a 3D graph", "Drag or arrow keys"),
            ("Move a 3D graph", "⇧ and drag, or ⇧ and arrow keys"),
        ]),
    ]

    @Environment(\.openSettings) private var openSettings
    @AppStorage(SettingsView.Pane.setting) private var pane

    var body: some View {
        let store = ShortcutStore.shared
        VStack(spacing: 0) {
            Form {
                ForEach(AppCommand.Menu.allCases) { menu in
                    let commands = menu.commands.filter { !store.shortcuts(for: $0).isEmpty }
                    if !commands.isEmpty {
                        Section("\(menu.title) Menu") {
                            ForEach(commands) { command in
                                let shortcuts = store.shortcuts(for: command)
                                row(
                                    command.title, shortcuts.map(\.symbols).joined(separator: " or "),
                                    spoken: shortcuts.map(\.spokenText).joined(separator: " or ")
                                )
                            }
                        }
                    }
                }
                ForEach(Self.gestures, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.items, id: \.name) { row($0.name, $0.action, spoken: nil) }
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Change Shortcuts…") {
                    pane = .shortcuts
                    openSettings()
                }
            }
            .padding(12)
        }
        .frame(minWidth: 400, idealWidth: 460, minHeight: 300, idealHeight: 640)
    }

    private func row(_ name: String, _ keys: String, spoken: String?) -> some View {
        LabeledContent(name) {
            Text(keys)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(spoken ?? keys)
        }
    }
}

#Preview {
    ShortcutsHelp()
}
