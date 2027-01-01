//
//  ModeSwitch.swift
//  PlumaPlot
//

import SwiftUI

/// What the window is for. The names of the cases are in files and in the settings, so they stay.
nonisolated enum AppMode: String, CaseIterable, Sendable {
    case graph, space, fractal

    var title: String {
        switch self {
        case .graph: "2D"
        case .space: "3D"
        case .fractal: "Fractal"
        }
    }

    /// What an exported file is called while the window has no name. Says more, as it is read without the switch.
    var exportName: String {
        switch self {
        case .graph: "Graph"
        case .space: "3D Graph"
        case .fractal: "Fractal"
        }
    }

    var systemImage: String {
        switch self {
        case .graph: "function"
        case .space: "cube"
        case .fractal: "sparkles"
        }
    }

    var command: AppCommand {
        switch self {
        case .graph: .showGraph
        case .space: .showSpace
        case .fractal: .showFractal
        }
    }
}

/// Goes at the top left, below the window's buttons. Shows only symbols where there is no room for more.
struct ModeSwitch: View {
    static let height = 32.0

    @Binding var mode: AppMode

    var body: some View {
        ViewThatFits(in: .horizontal) {
            picker.labelStyle(.titleOnly)
            picker.labelStyle(.iconOnly)
        }
    }

    private var picker: some View {
        GlassButtonGroup(paddedEdges: .all, padding: 3) {
            ForEach(AppMode.allCases, id: \.self) { item in
                let isSelected = item == mode
                Button { mode = item } label: {
                    Label(item.title, systemImage: item.systemImage)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .padding(.horizontal, 12)
                        .frame(height: Self.height - 6)
                        .background(.primary.opacity(isSelected ? 0.15 : 0), in: .capsule)
                        .contentShape(.capsule)
                }
                .help(item.title, for: item.command)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .fixedSize()
    }
}
