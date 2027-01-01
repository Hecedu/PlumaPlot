//
//  PlumaPlotApp.swift
//  PlumaPlot
//
//  Created by Hector Magana on 4/6/26.
//

import SwiftUI

@main
struct PlumaPlotApp: App {
    init() {
        #if DEBUG
        HiddenWindows.installIfWanted()
        #endif
        // Starts with an empty graph rather than with a panel to choose a file.
        UserDefaults.standard.register(defaults: ["NSShowAppCentricOpenPanelInsteadOfUntitledFile": false])
    }

    var body: some Scene {
        DocumentGroup {
            GraphDocument(.new())
        } editor: { file in
            ContentView(
                document: file.document,
                fileName: file.fileURL?.deletingPathExtension().lastPathComponent
            )
            // Starts over when going back to an earlier version.
            .id(ObjectIdentifier(file.document))
            .defaultAppStorage(.app)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 700)
        .commands { MenuCommands() }

        Settings {
            SettingsView().defaultAppStorage(.app)
        }

        Window(ShortcutsHelp.title, id: ShortcutsHelp.windowID) {
            ShortcutsHelp().defaultAppStorage(.app)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 460, height: 640)
        // Only from the Help menu, and not there again with the next launch.
        .commandsRemoved()
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
