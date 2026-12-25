//
//  ModeSwitch.swift
//  PlumaPlot
//

import SwiftUI

/// What the window is for.
nonisolated enum AppMode: CaseIterable {
    case graph, fractal

    var title: String {
        switch self {
        case .graph: "Graph"
        case .fractal: "Fractal"
        }
    }

    var systemImage: String {
        switch self {
        case .graph: "function"
        case .fractal: "sparkles"
        }
    }

    var key: KeyEquivalent {
        switch self {
        case .graph: "1"
        case .fractal: "2"
        }
    }
}

/// Goes next to the zoom controls. Shows only symbols where there is no room for more.
struct ModeSwitch: View {
    @Binding var mode: AppMode
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        ViewThatFits(in: .horizontal) {
            picker.labelStyle(.titleOnly)
            picker.labelStyle(.iconOnly)
        }
    }

    private var picker: some View {
        HStack(spacing: 0) {
            ForEach(AppMode.allCases, id: \.self) { item in
                let isSelected = item == mode
                Button { mode = item } label: {
                    Label(item.title, systemImage: item.systemImage)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(.primary.opacity(isSelected ? 0.15 : 0), in: .capsule)
                        .contentShape(.capsule)
                }
                .help("\(item.title) (⌘\(String(item.key.character)))")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(appearsActive ? .primary : .tertiary)
        .padding(3)
        .glassEffect(.regular.interactive(), in: .capsule)
        .fixedSize()
    }
}

/// The same choice in the View menu, for the window in front.
struct ModeCommands: Commands {
    @FocusedBinding(\.appMode) private var mode

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            ForEach(AppMode.allCases, id: \.self) { item in
                Toggle(item.title, isOn: Binding { mode == item } set: { _ in mode = item })
                    .keyboardShortcut(item.key)
                    .disabled(mode == nil)
            }
            Divider()
        }
    }
}

extension FocusedValues {
    @Entry var appMode: Binding<AppMode>?
}
