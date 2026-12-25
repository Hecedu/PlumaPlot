//
//  PlumaPlotApp.swift
//  PlumaPlot
//
//  Created by Hector Magana on 4/6/26.
//

import SwiftUI

@main
struct PlumaPlotApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 700)
        .commands {
            ModeCommands()
            FunctionCommands()
            // Shows and hides the sidebar from the View menu.
            InspectorCommands()
        }
    }
}
